# Godot Road Generator integration

The project vendors the upstream Road Generator as a pinned Git submodule.

- Upstream: https://github.com/TheDuckCow/godot-road-generator
- Pinned release: 0.9.5 (commit 7cbefde04e57a84499c5d8ba636c9cb4fd7d22c0)
- License: MIT
- Supported engine line: Godot 4.4+; upstream release notes report testing through Godot 4.8 beta 7.
- Editor plugin is enabled in project.godot.
- Android CI checks out submodules recursively before importing the project.

## How it fits this prototype

The Road Generator remains installed and enabled for isolated editor experiments in `scenes/road_generator_lab.tscn`. Runtime city roads are generated directly as deterministic ArrayMesh ribbons inside each streamed 200 m region. This avoids relying on editor-oriented RoadContainer rebuild callbacks for dynamically-created roads. Each road fragment includes an asphalt surface, collision mesh, continuous edge paint, and dashed center markings. The city-wide descriptors are clipped into region-local coordinates before mesh creation.

Next migration stages:
1. Validate the runtime road mesh, collision, and markings on an Android device.
2. Add proper junction geometry and intersection transitions.
3. Add overpasses and grade separation where the city road hierarchy requires them.
4. Keep district/building generation downstream of the authoritative road layout.

The upstream addon is intentionally pinned to a release rather than tracking its development branch, so upstream changes cannot silently break the project.
