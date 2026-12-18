# Architecture

```mermaid
flowchart LR
  subgraph Client["Godot 4.8 client (Web / Android / iOS)"]
    IN["InputSource\nkeyboard · gamepad · touch"] --> RV["RunView\n60 Hz fixed step + rendering/juice"]
    RV --> SIM["Sim (deterministic)\nstructure-of-arrays, spatial grid"]
    SIM --> EV["events"] --> RV
    RV --> REC["Recorder\nRLE input log"]
    REC --> HASH["replay hash (SHA-256)"]
    RV --> HUD["HUD / menus (code-built UI)"]
    NET["Net autoload\nHTTPRequest + offline queue"]
    APP["App autoload\nsettings · profile · transitions"]
    SFX["Sfx autoload\nbaked WAVs"]
  end
  subgraph Server["Django + DRF"]
    API["/api/v1: register · daily · scores · leaderboard · around-me"]
    VAL["validation: formula · bounds · tag · rate limit"]
    DB[("PostgreSQL / SQLite")]
    ADM["Django admin: ban devices"]
  end
  HASH --> NET
  NET <-->|HTTPS JSON| API
  API --> VAL --> DB
  ADM --> DB
```

## Determinism contract
`Sim` is a pure function of `(seed, modifier, map, input stream)`:
- two `Rng` streams (spawns, upgrade offers) - splitmix64 on integers only, verified against a Python reference in tests;
- fixed `DT = 1/60`; wall-clock time, engine RNG and frame rate never enter the sim;
- the view only reads sim state; hit-stop/shake/particles are cosmetic and use the engine RNG;
- inputs are quantized to integers (`-100..100` in steps of 25) and recorded with their tick, so `Replay.run` reproduces a run bit-for-bit on the same platform (see `tests/test_sim.gd`).

## Layout
- `game/scripts/sim/` - Rng, Defs (content tables), Sim, Recorder, Replay (no node dependencies)
- `game/scripts/core/` - autoloads (App, Sfx, Net) and input sources
- `game/scripts/run_view.gd`, `game/scripts/ui/` - presentation
- `backend/` - Django project (`dune/`) and API app (`api/`)
