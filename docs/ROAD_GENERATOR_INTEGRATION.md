# Godot Road Generator integration

The project vendors the upstream Road Generator as a pinned Git submodule.

- Upstream: https://github.com/TheDuckCow/godot-road-generator
- Pinned release: 0.9.5 (commit 7cbefde04e57a84499c5d8ba636c9cb4fd7d22c0)
- License: MIT
- Supported engine line: Godot 4.4+; upstream release notes report testing through Godot 4.8 beta 7.
- Editor plugin is enabled in project.godot.
- Android CI checks out submodules recursively before importing the project.

## Current implementation

- Runtime road integration and central-city detailing: Android release 0.1.40.
- Road texture: `assets/textures/corroded_asphalt.svg` (seamless tileable asphalt).

## How it fits this prototype

The pinned Road Generator is the active runtime road system. Each streamed 200 m region creates one `RoadManager` and deterministic `RoadContainer` / `RoadPoint` chains from the city-wide road descriptors. The addon generates the road surfaces, segment geometry and collision bodies; routes are clipped to region-local coordinates before their points are created. A separate lightweight overlay draws worn edge and center markings. Every road container receives the shared seamless corroded-asphalt material. The old hand-built asphalt ribbons and temporary guaranteed cross-road connectors have been removed.

Next migration stages:
1. Validate Road Generator road surfaces, collision and markings on an Android device.
2. Add proper junction geometry and intersection transitions where streamed route fragments meet.
3. Expand central blocks with parking areas, pedestrian plazas and service courts rather than oversized arterial roads.
4. Add overpasses and grade separation only where the city road hierarchy requires them.

The upstream addon is intentionally pinned to a release rather than tracking its development branch, so upstream changes cannot silently break the project.
