#!/usr/bin/env python3
"""Read-only inventory/audit of every mesh instance in the source city GLB."""
import json, math, os, hashlib
import numpy as np
import trimesh

GLB = os.environ.get("CITY_GLB", "city_map.glb")
DROP = 180.0
TARGET_HEIGHT = 326.0
PLATFORM_Y = 0.0

scene = trimesh.load(GLB, force="scene", process=False)
if not isinstance(scene, trimesh.Scene) or not scene.geometry:
    raise SystemExit("ERROR: GLB contains no scene geometry")

parents = dict(scene.graph.transforms.parents)
instances = []
all_vertices = []
for node in scene.graph.nodes_geometry:
    transform, geom_name = scene.graph[node]
    geom = scene.geometry[geom_name]
    if not isinstance(geom, trimesh.Trimesh) or not len(geom.vertices):
        continue
    path = []
    current = str(node)
    seen = set()
    while current and current not in seen:
        seen.add(current)
        path.append(current)
        parent = parents.get(current)
        if parent is None:
            break
        current = str(parent)
    path.reverse()
    vertices = trimesh.transform_points(np.asarray(geom.vertices), transform)
    faces = np.asarray(geom.faces)
    lo, hi = vertices.min(axis=0), vertices.max(axis=0)
    # The transformed local up axis is a reliable instance-transform tilt measure;
    # it does not infer a building's orientation from facade geometry.
    up = np.asarray(transform[:3, :3]) @ np.array([0.0, 1.0, 0.0])
    up /= max(float(np.linalg.norm(up)), 1e-12)
    tilt = math.degrees(math.acos(min(1.0, abs(float(up[1])))))
    tri = vertices[faces]
    edges = np.stack([
        np.linalg.norm(tri[:,1]-tri[:,0], axis=1),
        np.linalg.norm(tri[:,2]-tri[:,1], axis=1),
        np.linalg.norm(tri[:,0]-tri[:,2], axis=1)], axis=1)
    ratios = edges.max(axis=1) / np.maximum(edges.min(axis=1), 1e-9)
    longest = edges.max(axis=1)
    tri_min = tri[:,:,1].min(axis=1)
    tri_max = tri[:,:,1].max(axis=1)
    # Current runtime applies scale based on actual BuildingMesh groups, anchors
    # their lowest base to Y=0, then lowers the whole city by 180m.
    instances.append({
        "node": str(node), "geometry": str(geom_name), "hierarchy": path,
        "vertices": int(len(vertices)), "triangles": int(len(faces)),
        "bounds_min": lo.tolist(), "bounds_max": hi.tolist(),
        "local_mesh_transform_tilt_degrees": tilt,
        "tilt_flag_over_5deg": bool(tilt > 5.0),
        "long_thin_triangle_candidates": int(np.count_nonzero((ratios > 30.0) & (longest > 8.0))),
        "max_edge_ratio": float(ratios.max()) if len(ratios) else 0.0,
        "triangles_below_source_y0": int(np.count_nonzero(tri_max < -1e-4)),
        "triangles_crossing_source_y0": int(np.count_nonzero((tri_min < -1e-4) & (tri_max >= -1e-4))),
    })
    all_vertices.append(vertices)

if not instances:
    raise SystemExit("ERROR: no mesh instances found")
all_pts = np.vstack(all_vertices)
# Source-coordinate inventory only. Do not pretend this is the runtime clipping plane:
# runtime Y uses BuildingMesh group bounds, target height, and the 180m forced drop.
report = {
    "source": GLB,
    "source_sha256_actual": hashlib.sha256(open(GLB,"rb").read()).hexdigest(),
    "coordinate_model": {
        "target_building_height_m": TARGET_HEIGHT,
        "forced_city_drop_m": DROP,
        "platform_top_y": PLATFORM_Y,
        "runtime_alignment_formula": "scale = 326 / tallest BuildingMesh group height; root Y = -building_ground_y * scale - 180m",
        "warning": "Per-mesh source Y=0 counts are diagnostic only; final clipping plane must be transformed through the exact runtime alignment."
    },
    "scene_hierarchy": {
        "geometry_nodes": len(instances),
        "all_node_names": [str(n) for n in scene.graph.nodes],
        "parent_map": {str(k): str(v) for k,v in parents.items()},
        "geometry_name_to_instance_count": {str(g): sum(1 for x in instances if x["geometry"] == str(g)) for g in scene.geometry}
    },
    "source_bounds": {"min": all_pts.min(axis=0).tolist(), "max": all_pts.max(axis=0).tolist()},
    "summary": {
        "mesh_instances": len(instances),
        "unique_geometry_objects": len(scene.geometry),
        "total_triangles": int(sum(x["triangles"] for x in instances)),
        "instances_with_transform_tilt_over_5deg": sum(x["tilt_flag_over_5deg"] for x in instances),
        "long_thin_triangle_candidates": sum(x["long_thin_triangle_candidates"] for x in instances),
        "triangles_below_source_y0": sum(x["triangles_below_source_y0"] for x in instances),
        "triangles_crossing_source_y0": sum(x["triangles_crossing_source_y0"] for x in instances)
    },
    "mesh_instances": instances,
    "safety": "READ ONLY. Original GLB and textures are untouched. No cleanup has been applied."
}
with open("city-geometry-audit.json","w",encoding="utf-8") as f:
    json.dump(report,f,ensure_ascii=False,indent=2)
with open("city-geometry-audit.txt","w",encoding="utf-8") as f:
    f.write("CITY GEOMETRY AUDIT (READ ONLY)\\n")
    f.write(json.dumps(report["coordinate_model"],ensure_ascii=False,indent=2)+"\\n\\n")
    f.write(json.dumps(report["summary"],ensure_ascii=False,indent=2)+"\\n\\n")
    f.write("SCENE NODES / HIERARCHY\\n")
    f.write(json.dumps(report["scene_hierarchy"],ensure_ascii=False,indent=2)+"\\n\\n")
    for item in instances:
        f.write(json.dumps(item,ensure_ascii=False)+"\\n")
print(json.dumps(report["summary"],ensure_ascii=False))
print("Read-only mesh inventory complete.")
