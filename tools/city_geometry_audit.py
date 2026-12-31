#!/usr/bin/env python3
"""Read-only, runtime-aligned inventory of every BuildingMesh group in the source GLB."""
import json, math, os, hashlib
import numpy as np
import trimesh
GLB=os.environ.get("CITY_GLB","city_map.glb"); DROP=180.0; TARGET_HEIGHT=326.0; PLATFORM_Y=0.0
scene=trimesh.load(GLB,force="scene",process=False)
if not isinstance(scene,trimesh.Scene) or not scene.geometry: raise SystemExit("ERROR: GLB contains no scene geometry")
parents=dict(scene.graph.transforms.parents); groups={}; all_pts=[]; node_matrices={}
for node in scene.graph.nodes_geometry:
    transform,geom_name=scene.graph[node]; geom=scene.geometry[geom_name]
    if not isinstance(geom,trimesh.Trimesh) or not len(geom.vertices): continue
    path=[]; cur=str(node); seen=set()
    while cur and cur not in seen:
        seen.add(cur); path.append(cur); parent=parents.get(cur)
        if parent is None: break
        cur=str(parent)
    path.reverse(); group=next((x for x in reversed(path[:-1]) if x.startswith("BuildingMesh")),"__UNASSIGNED__")
    pts=trimesh.transform_points(np.asarray(geom.vertices),transform); faces=np.asarray(geom.faces)
    lo,hi=pts.min(axis=0),pts.max(axis=0); tri=pts[faces]
    edges=np.stack([np.linalg.norm(tri[:,1]-tri[:,0],axis=1),np.linalg.norm(tri[:,2]-tri[:,1],axis=1),np.linalg.norm(tri[:,0]-tri[:,2],axis=1)],axis=1)
    ratios=edges.max(axis=1)/np.maximum(edges.min(axis=1),1e-9); longest=edges.max(axis=1)
    area2=np.linalg.norm(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]),axis=1)
    mesh_diag=max(float(np.linalg.norm(hi-lo)),1e-12)
    degenerate=int(np.count_nonzero((edges.min(axis=1)<mesh_diag*1e-6)|(area2<mesh_diag*mesh_diag*1e-10)))
    item=groups.setdefault(group,{"group":group,"mesh_nodes":[],"vertices":0,"triangles":0,"bounds_min":lo.tolist(),"bounds_max":hi.tolist(),"long_thin_candidates":0,"degenerate_candidates":0})
    item["mesh_nodes"].append(str(node)); item["vertices"]+=len(pts); item["triangles"]+=len(faces)
    item["bounds_min"]=np.minimum(item["bounds_min"],lo).tolist(); item["bounds_max"]=np.maximum(item["bounds_max"],hi).tolist()
    item["long_thin_candidates"]+=int(np.count_nonzero((ratios>30)&(longest>0.02)))
    item["degenerate_candidates"]+=degenerate; all_pts.append(pts); node_matrices[str(node)]=np.asarray(transform)
containers=[n for n in scene.graph.nodes if "San Francisco" in str(n)]
container=containers[0] if containers else None
container_world=np.asarray(scene.graph.get(container)[0]) if container else np.eye(4)
container_inv=np.linalg.inv(container_world)
group_axes=[]
for name,item in groups.items():
    if name=="__UNASSIGNED__": continue
    gw,_=scene.graph.get(name); rel=container_inv@np.asarray(gw)
    up=rel[:3,:3]@np.array([0.,1.,0.]); up=up/max(np.linalg.norm(up),1e-12)
    item["group_up_axis_relative_to_city_container"]=up.tolist()
    group_axes.append(up)
# All imported building groups share a common transform. Compare each group to
# the dominant group axis to isolate individual deviations from global conversion.
dominant=np.mean(np.asarray(group_axes),axis=0); dominant=dominant/max(np.linalg.norm(dominant),1e-12)
for name,item in groups.items():
    if name=="__UNASSIGNED__": continue
    up=np.asarray(item["group_up_axis_relative_to_city_container"])
    item["tilt_from_dominant_building_axis_deg"]=math.degrees(math.acos(min(1.,abs(float(np.dot(up,dominant))))))
    item["group_axis_angle_from_world_y_deg"]=math.degrees(math.acos(min(1.,abs(float(up[1])))))
    size=np.asarray(item["bounds_max"])-np.asarray(item["bounds_min"])
    item["root_space_size"]=size.tolist(); item["root_space_height_y"]=float(size[1])
    item["source_root_bottom_y"]=float(item["bounds_min"][1]); item["source_root_top_y"]=float(item["bounds_max"][1])
all_pts=np.vstack(all_pts); valid=[x for x in groups.values() if x["group"]!="__UNASSIGNED__"]
if not valid: raise SystemExit("ERROR: no BuildingMesh groups found")
tallest=max(valid,key=lambda x:x["root_space_height_y"]); tallest_h=tallest["root_space_height_y"]
ground=min(x["source_root_bottom_y"] for x in valid); scale=TARGET_HEIGHT/max(tallest_h,1e-12)
def runtime_y(y): return (y-ground)*scale-DROP
for x in valid:
    x["runtime_y_min_after_alignment"]=runtime_y(x["source_root_bottom_y"])
    x["runtime_y_max_after_alignment"]=runtime_y(x["source_root_top_y"])
    x["runtime_height_m"]=x["root_space_height_y"]*scale
    x["geometry_below_platform_after_forced_drop"]=x["runtime_y_min_after_alignment"]<PLATFORM_Y-1e-4
report={
 "source":GLB,"source_sha256_actual":hashlib.sha256(open(GLB,"rb").read()).hexdigest(),
 "runtime_alignment":{"platform_top_y":PLATFORM_Y,"forced_city_drop_m":DROP,"target_tallest_building_height_m":TARGET_HEIGHT,
 "tallest_group":tallest["group"],"source_tallest_group_height":tallest_h,"scale_factor":scale,
 "lowest_building_group_base_source_y":ground,"runtime_y_formula":"(source_root_y - lowest_building_group_base_y) * scale_factor - 180m",
 "note":"Full scene-root transforms and BuildingMesh parent aggregation, matching Godot _transform_to_root_local and _collect_building_bounds."},
 "scene":{"all_geometry_nodes":len(node_matrices),"building_groups":len(valid),"unassigned_mesh_nodes":len(groups.get("__UNASSIGNED__",{}).get("mesh_nodes",[])),
 "common_city_container":str(container),"common_container_world_matrix":container_world.tolist(),
 "common_container_up_axis":(container_world[:3,:3]@np.array([0.,1.,0.])).tolist(),
 "dominant_building_group_up_axis":dominant.tolist(),
 "dominant_axis_angle_from_world_y_deg":math.degrees(math.acos(min(1.,abs(float(dominant[1])))))},
 "summary":{"building_groups":len(valid),"total_triangles":int(sum(x["triangles"] for x in groups.values())),
 "tallest_group":tallest["group"],"tallest_height_m":TARGET_HEIGHT,
 "groups_with_individual_tilt_over_5deg":sum(x["tilt_from_dominant_building_axis_deg"]>5 for x in valid),
 "dominant_building_axis_angle_from_world_y_deg":math.degrees(math.acos(min(1.,abs(float(dominant[1]))))),
 "groups_with_geometry_below_platform_after_drop":sum(x["geometry_below_platform_after_forced_drop"] for x in valid),
 "long_thin_triangle_candidates":sum(x["long_thin_candidates"] for x in groups.values()),
 "degenerate_triangle_candidates":sum(x["degenerate_candidates"] for x in groups.values()),
 "runtime_lowest_geometry_y":min(x["runtime_y_min_after_alignment"] for x in valid),
 "runtime_highest_geometry_y":max(x["runtime_y_max_after_alignment"] for x in valid)},
 "building_groups":sorted(valid,key=lambda x:x["group"]),
 "safety":"READ ONLY. Original GLB and textures are untouched; no cleanup applied."}
with open("city-geometry-audit.json","w",encoding="utf-8") as f: json.dump(report,f,ensure_ascii=False,indent=2)
with open("city-geometry-audit.txt","w",encoding="utf-8") as f:
    f.write("CITY GEOMETRY AUDIT (READ ONLY)\n")
    for key in ("runtime_alignment","scene","summary"): f.write(json.dumps(report[key],ensure_ascii=False,indent=2)+"\n\n")
    for x in report["building_groups"]: f.write(json.dumps(x,ensure_ascii=False)+"\n")
print(json.dumps(report["summary"],ensure_ascii=False)); print("Container:",container,"; groups:",len(valid),"; report complete.")
