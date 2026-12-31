#!/usr/bin/env python3
"""Read-only geometry audit for the source city GLB. Never modifies the source."""
import json, math, os
from collections import defaultdict
import numpy as np
import trimesh

GLB = os.environ.get("CITY_GLB", "city_map.glb")
DROP = 180.0
TARGET_HEIGHT = 326.0
PLATFORM_Y = 0.0

scene = trimesh.load(GLB, force="scene", process=False)
if not isinstance(scene, trimesh.Scene) or not scene.geometry:
    raise SystemExit("ERROR: GLB contains no scene geometry")

# Collect every mesh instance with its full node transform and hierarchy path.
instances = []
all_building_points = []
for node_name in scene.graph.nodes_geometry:
    transform, geom_name = scene.graph[node_name]
    geom = scene.geometry[geom_name]
    if not isinstance(geom, trimesh.Trimesh) or len(geom.vertices) == 0:
        continue
    path = scene.graph.transforms.parents.get(node_name, [])
    names = [str(x) for x in path] + [str(node_name)]
    building_name = next((n for n in reversed(names) if n.startswith("BuildingMesh")), None)
    verts = trimesh.transform_points(np.asarray(geom.vertices), transform)
    instances.append((str(node_name), geom_name, building_name, verts, np.asarray(geom.faces), transform))
    if building_name:
        all_building_points.append((building_name, verts))

if not instances:
    raise SystemExit("ERROR: no mesh instances found")

groups = defaultdict(list)
for name, pts in all_building_points:
    groups[name].append(pts)
if not groups:
    raise SystemExit("ERROR: no BuildingMesh groups found; refusing to guess building boundaries")

building_stats = []
for name, chunks in groups.items():
    pts = np.vstack(chunks)
    lo, hi = pts.min(axis=0), pts.max(axis=0)
    center = pts - pts.mean(axis=0)
    # Principal axis with greatest vertical contribution is a conservative tilt indicator.
    cov = np.cov(center, rowvar=False) if len(pts) > 3 else np.eye(3)
    vals, vecs = np.linalg.eigh(cov)
    axis = vecs[:, int(np.argmax(vals))]
    angle = math.degrees(math.acos(min(1.0, abs(float(axis[1])))))
    building_stats.append({
        "name": name, "vertices": int(len(pts)),
        "bounds_min": lo.tolist(), "bounds_max": hi.tolist(),
        "height_source_units": float(hi[1]-lo[1]),
        "tilt_pca_degrees": angle,
        "tilt_flag_over_5deg": bool(angle > 5.0),
    })

tallest = max(b["height_source_units"] for b in building_stats)
scale = TARGET_HEIGHT / tallest
# Match current game alignment: center complete city bounds on region, align building base to 0, then apply requested 180m drop.
building_ground = min(b["bounds_min"][1] for b in building_stats)
all_pts = np.vstack([i[3] for i in instances])
city_center = (all_pts.min(axis=0) + all_pts.max(axis=0)) / 2.0
world_y_offset = -building_ground * scale - DROP

mesh_stats = []
below_triangles = 0
spike_candidates = []
for node, geom_name, building, verts, faces, transform in instances:
    world = verts * scale
    world[:, 1] += world_y_offset
    tri = world[faces]
    tri_min = tri[:, :, 1].min(axis=1)
    tri_max = tri[:, :, 1].max(axis=1)
    below = int(np.count_nonzero(tri_max < PLATFORM_Y - 1e-4))
    crossing = int(np.count_nonzero((tri_min < PLATFORM_Y - 1e-4) & (tri_max >= PLATFORM_Y - 1e-4)))
    below_triangles += below
    edges = np.stack([
        np.linalg.norm(tri[:,1]-tri[:,0], axis=1),
        np.linalg.norm(tri[:,2]-tri[:,1], axis=1),
        np.linalg.norm(tri[:,0]-tri[:,2], axis=1)], axis=1)
    longest = edges.max(axis=1)
    shortest = np.maximum(edges.min(axis=1), 1e-9)
    ratios = longest / shortest
    candidate_count = int(np.count_nonzero((ratios > 30.0) & (longest > 8.0)))
    if candidate_count:
        spike_candidates.append({"node": node, "geometry": geom_name, "triangles": candidate_count,
                                 "max_edge_ratio": float(ratios.max())})
    mesh_stats.append({"node": node, "geometry": geom_name, "building_group": building,
                       "vertices": int(len(verts)), "triangles": int(len(faces)),
                       "triangles_fully_below_platform": below, "triangles_crossing_platform": crossing,
                       "long_thin_triangle_candidates": candidate_count})

report = {
    "source": GLB, "source_sha256_expected": "da695772f33471aeaa9a7111f9ef3fc5a27f3e5466f4aa5c6e0bc639282de17b",
    "coordinate_model": {"target_building_height_m": TARGET_HEIGHT, "scale_factor": scale,
                         "forced_city_drop_m": DROP, "platform_top_y": PLATFORM_Y,
                         "world_y_offset_applied_after_scale": world_y_offset},
    "summary": {"mesh_instances": len(instances), "building_groups": len(building_stats),
                "total_triangles": int(sum(x["triangles"] for x in mesh_stats)),
                "triangles_fully_below_platform": below_triangles,
                "buildings_flagged_tilt_over_5deg": sum(x["tilt_flag_over_5deg"] for x in building_stats),
                "nodes_with_long_thin_triangle_candidates": len(spike_candidates)},
    "buildings": sorted(building_stats, key=lambda x: x["name"]),
    "mesh_instances": mesh_stats,
    "spike_candidates": spike_candidates,
    "safety": "READ ONLY. No geometry or textures were modified. Review report before destructive cleanup."
}
with open("city-geometry-audit.json", "w", encoding="utf-8") as f:
    json.dump(report, f, ensure_ascii=False, indent=2)
with open("city-geometry-audit.txt", "w", encoding="utf-8") as f:
    f.write("CITY GEOMETRY AUDIT (READ ONLY)\\n")
    f.write(json.dumps(report["coordinate_model"], indent=2) + "\\n\\n")
    f.write(json.dumps(report["summary"], indent=2) + "\\n\\n")
    f.write("BUILDINGS\\n")
    for b in sorted(building_stats, key=lambda x: x["name"]):
        f.write(f'{b["name"]}: height={b["height_source_units"]:.3f} source units; PCA tilt={b["tilt_pca_degrees"]:.2f} deg; vertices={b["vertices"]}; flag={b["tilt_flag_over_5deg"]}\\n')
    f.write("\\nLONG/THIN TRIANGLE CANDIDATES\\n")
    for x in spike_candidates:
        f.write(f'{x["node"]} / {x["geometry"]}: {x["triangles"]} candidate triangles; max edge ratio={x["max_edge_ratio"]:.1f}\\n')
print(json.dumps(report["summary"], ensure_ascii=False))
print("Read-only geometry audit complete.")
