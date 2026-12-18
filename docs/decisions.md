# Decisions

| # | Decision | Reason |
|---|----------|--------|
| 1 | Godot 4.8 (latest stable at project start), GDScript | Per brief; 4.8 is the newest stable on godotengine.org archive |
| 2 | `gl_compatibility` renderer | Runs in browsers and on low-end phones |
| 3 | Web export with `thread_support=false` | Works on static hosts (itch.io) without COOP/COEP headers |
| 4 | Godot project lives in `game/`, backend in `backend/` | Keeps exports and CI paths simple |
| 5 | Files must be written as UTF-8 **without BOM** | Godot fails to parse `.tscn`/`project.godot` with a BOM |