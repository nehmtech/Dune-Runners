# Dune Runners

Daily-seed 2D top-down arcade roguelite (Godot 4.8, GDScript) for Web, Android and iOS, with a Django leaderboard backend.

**Status: milestone 1 of 10 (skeleton).** No gameplay yet. Measured results will be added only when they come from real runs.

## Layout
- `game/` Godot project
- `backend/` Django API (milestone 7)
- `docs/` decisions, environment report, optimization log
- `.github/workflows/` CI

## Build web (from a fresh clone)
```
mkdir -p build/web
godot --headless --path game --import
godot --headless --path game --export-release Web
```
Requires Godot 4.8 and its export templates.