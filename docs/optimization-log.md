# Optimization log

All numbers were measured on the dev machine: Windows 11 laptop, **Intel UHD 620 iGPU**, Godot 4.8 `gl_compatibility`, release editor binary.
**Caveat:** this machine was shared with other apps (Teams, WebView2, an Android emulator); identical runs varied by up to ~40% and, late in the session, ran 2-4x slower than early runs. Treat values as indicative; raw data is in `docs/bench-sim-collision.csv` and the commands below are reproducible. **No phone was benchmarked.**

Tools: `tests/bench.gd` (headless sim, stress-filled with N enemies, god mode, 600 ticks), `tests/bench_run.gd` (a whole 5:00 run), and in-window perf mode: `godot --path game res://scenes/run.tscn -- --bot --stress=N --perf=6` (vsync off, 2 s warm-up, 6 s sample).

## 1. Spatial hash grid for collision (sim) - biggest win
Naive O(n^2) separation/projectile/blade tests versus a uniform grid (cell 64). Mean sim ms/tick, headless, single runs:

| enemies | naive | grid 64 |
|---|---|---|
| 250 | 28.6 | 5.15 |
| 500 | 116.4 | 12.9 |
| 1000 | 519.0 | 43.1 |

## 2. Cell size 64 -> 48
Largest non-boss pair radius sum is 40, so 48 still guarantees neighbours; fewer candidates per query.

| enemies | grid 64 | grid 48 |
|---|---|---|
| 250 | 5.15 | 3.65 |
| 500 | 12.9 | 8.8 |
| 1000 | 43.1 | 26.5 |

Trade-off: boss (radius 46) separation/hit tests can miss pairs 48-66 px apart; accepted (cosmetic).

## 3. Staggered separation (every other tick, double strength)
| enemies | grid 48 | + stagger |
|---|---|---|
| 250 | 3.65 | 2.20 |
| 500 | 8.8 | 5.25 |
| 1000 | 26.5 | 13.8 |

## 4. MultiMesh rendering for enemies and gems (render)
Before: per-enemy `draw_transform` + `draw_colored_polygon` + `draw_polyline` (polygon re-triangulated every frame). After: 1 precomputed mesh per type, `MultiMesh` buffers filled in one pass, outline = slightly larger mesh underneath. In-window, Intel UHD 620, bot, `--stress=N`:

| enemies | before fps (mean) | after fps (mean) |
|---|---|---|
| 0 | 286 | 232 |
| 100 | 117 | 193 |
| 250 | 34.7 | 101.9 |
| 500 | 13.8 | 39.2 |
| 1000 | - | 13.7 |

(0 enemies is slightly slower after: extra nodes/overlay. Late-session re-measure under heavy machine load: 100 -> ~177, 250 -> ~83, 500 -> ~21.6 fps with sim 16 ms/tick, i.e. the sim, not rendering, is the limit at 500 on this machine.)

## 5. Unrolled neighbour scan + cached per-enemy radius
Replaced `range()/clampi/maxi/mini` per enemy with a 3x3 unrolled index walk and an `erad` array. **Inconclusive**: results (6.4-9.9 ms at 500 for identical code) sat inside machine noise, so no gain is claimed. Kept: it is not slower and removes calls from the hottest loop.

## 6. Pre-baked audio (boot time)
Runtime synthesis of 12 sfx + a 10 s music loop in GDScript: `SFX_BUILD_MS` **917-1353 ms** (headless desktop). Now baked to `assets/audio/*.wav` (481 KB): **15 ms** in the browser, **30 ms** on the Android emulator. Android emulator engine-side boot (to menu): 38-67 s before (software GL, loaded host) -> 18.5 s after (single measurement).

## 7. Realistic load (not synthetic)
A god-mode kiting bot playing a full 5:00 run (seed 4242, `tests/bench_run.gd`): enemies alive 4 / 54 / 131 / 258 / 254 / 287 / 196 / 267 / 225 / 420 at 0:30...5:00; mean sim 0.09 -> 3.4-5.5 ms/tick (includes the bot's own O(n) decision loop); worst tick 38 ms (a spike, likely GC/OS noise).

## Pooling and allocations
Enemies, projectiles, gems, particles and damage numbers are fixed-size pools (`Sim.MAX_ENEMIES=1200`, `MAX_PROJ=600`, `MAX_GEMS=1200`; view pools 700/40); the grid is a flat `PackedInt32Array` rebuilt with `fill()`; the polyline buffer is reused. Allocation was not profiled with a memory profiler; "no per-frame allocation" is a design goal, not a measured claim.

## Not done / next
Moving the sim hot loop to a GDExtension or fewer GDScript calls would be the next step for 500+ enemies at 60 fps on phones; LOD (skip far enemy updates) is another cheap option.
