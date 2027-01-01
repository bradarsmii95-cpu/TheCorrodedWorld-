# Godot Road Generator integration

The project vendors the upstream Road Generator as a pinned Git submodule.

- Upstream: https://github.com/TheDuckCow/godot-road-generator
- Pinned release: 0.9.5 (commit 7cbefde04e57a84499c5d8ba636c9cb4fd7d22c0)
- License: MIT
- Supported engine line: Godot 4.4+; upstream release notes report testing through Godot 4.8 beta 7.
- Editor plugin is enabled in project.godot.
- Android CI checks out submodules recursively before importing the project.

## How it fits this prototype

The existing streamed road mesh remains the live world road source for now. It already matches the 200 m region boundaries, current city hierarchy, road markings, and overpass geometry. Replacing it in one step would risk breaking the playable prototype before the Road Generator's intersection and region-streaming behavior is adapted.

The Road Generator is now installed and available in the editor. The isolated `scenes/road_generator_lab.tscn` scene is a small working-space example for learning its RoadManager / RoadContainer / RoadPoint model.

Next migration stages:
1. Validate generated segment geometry and collision in the lab scene.
2. Build city-wide road descriptors in global coordinates, independent of streamed regions.
3. Convert descriptors into RoadContainers / RoadPoints with deterministic clipping at 200 m region edges.
4. Replace existing road geometry class-by-class only after matching current road widths, markings, intersections, and overpass levels.
5. Keep district/building generation downstream of the authoritative road layout.

The upstream addon is intentionally pinned to a release rather than tracking its development branch, so upstream changes cannot silently break the project.
