# The Corroded World

A clean-start 3D Android game project built with Godot 4.8.

## Current milestone
A minimal 3D test world and an automated Android APK build through GitHub Actions.

## Build
Every push to `main` starts the Android build workflow. The resulting APK is published as a workflow artifact.

## Project rules
- Godot 4.8 Standard (GDScript), no C#.
- Android is the first target.
- Keep the project self-contained and buildable in GitHub Actions.
- Do not import code or assets from the legacy CORRODE repository.
