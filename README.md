# The Corroded World

A clean-start 3D Android game project built with Godot 4.8 (GDScript).

## World foundation

- Unique city footprint: **20 × 20 km (400 km²)**, bounded by coordinates -10,000 m..+10,000 m on both horizontal axes.
- Spatial hierarchy: **20 × 20 districts**; each district is **1 × 1 km** and contains **5 × 5 blocks**.
- A block is also the streaming region: **200 × 200 m**.
- City region coordinates are stable grid indices from 0 to 99; region 50,50 is the initial street.
- Only a neighborhood around the player is kept instantiated. Distant regions are released.
- The city boundary is not a world boundary. Regions outside the unique city use a separate peripheral scene path and continue outward; there is no wraparound or opposite-edge teleport.
- Region-owned dictionaries load from and save to separate JSON files when region scenes are loaded and unloaded.
- Shared metric scale and coordinate conversion rules live in one place.

## Architecture rules

1. One system, one responsibility. Systems communicate through explicit interfaces/signals.
2. Keep data separate from behavior; avoid hidden node-path dependencies and unnecessary singletons.
3. Region scenes own only their local content. The partition manager owns load/unload lifecycle, not gameplay.
4. Save region state before unloading it. Never make persistence depend on a region remaining in memory.
5. Reuse shared meshes, materials, textures, and modular building parts. Do not duplicate assets per district.
6. Use simplified collision geometry; decorative meshes do not automatically receive physics collision.
7. Do not build the whole city as one giant scene. Districts and blocks are independently addressable.
8. Keep the world grid and save IDs deterministic. Do not change their coordinate rules casually after content/save data exists.
9. Keep the unique city hand-authored; peripheral composition may be varied from stable coordinate-based seeds.
10. Android is the first target. Godot 4.8 Standard/GDScript only; no C# and no legacy-project imports.

## Current milestone

The grid, stable region identity, streaming lifecycle, separate city/periphery scene paths, and region-state save/load lifecycle are established. The initial street remains a small blockout inside the city. District/building content and the actual procedural peripheral compositions are still future work.

## Build

Every push to `main` starts the Android build workflow. The release page publishes a directly downloadable APK; the Actions artifact is retained as a secondary CI copy.


## City geometry audit

The original city GLB is preserved unchanged. Geometry inventory and alignment diagnostics run separately; Android releases are published only for commits marked `[release]` or an explicitly approved manual workflow dispatch.

## Interim city cleanup 0.1.25

The interim city asset is generated and clipped by Godot 4.8/GDScript against the exact runtime platform plane, then bundled as a native Godot PackedScene so a second GLTF import cannot undo the cut. The original source GLB remains unchanged.

- 105 source building groups inspected; 98 mesh instances retain visible geometry above the platform.
- 70,616 triangles were fully removed below the cut; clipped boundary triangles were rebuilt with interpolated vertex attributes.
- Validation: 319,635 output triangles, 98 material slots, 92 texture references, and zero exported vertices below the cut plane.
- Original source scale, ground anchor, and horizontal city center are retained by the runtime alignment code. Runtime bounds are measured from transformed mesh vertices, not overestimated rotated AABBs, so the platform cut is checked against actual geometry.
- This is an interim phone-test build. The separate audit for anomalous spikes and individual building lean is still pending.

## Обзор карты

Во время игры кнопка «ОБЗОР КАРТЫ» переключает камеру в вид сверху. Масштабирование выполняется сведением и разведением двух пальцев, перемещение карты — сдвигом обоих пальцев.


## Release 0.1.42

- Fix continuous ground rendering so the world surface no longer covers city geometry.
- Start-region loading is queued and processed incrementally to avoid synchronous generation during the Start button handler.
