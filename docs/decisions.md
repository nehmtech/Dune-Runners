# Decisions

| # | Decision | Reason |
|---|----------|--------|
| 1 | Godot 4.8 (latest stable at project start), GDScript | Per brief; 4.8 was the newest stable on the Godot download archive |
| 2 | `gl_compatibility` renderer | Runs in browsers and on low-end phones |
| 3 | Web export single-threaded (`thread_support=false`) | Works on static hosts (itch.io) without COOP/COEP headers |
| 4 | Godot project in `game/`, backend in `backend/` | Simple export and CI paths |
| 5 | Files written as UTF-8 **without BOM** | Godot cannot parse `.tscn`/`project.godot` with a BOM |
| 6 | **Own tiny test runner** (`game/tests/run_tests.gd`) instead of gdUnit4/GUT | **Override of the brief, written reason:** zero third-party addon to vendor or keep compatible with a brand-new Godot minor; the sim is plain GDScript so assertions are enough. Tests are discovered by `test_*.gd`/`test_*` naming and run headless in CI. Easy to migrate to GUT/gdUnit4 later if wanted. |
| 7 | Simulation is a node-free class (`Sim`) with structure-of-arrays and a spatial grid; no per-enemy nodes | Determinism, replay verification, headless tests, and performance (hundreds of enemies) |
| 8 | Enemies/gems rendered with `MultiMesh` (precomputed meshes) | `draw_colored_polygon` re-triangulated every enemy every frame (measured: see optimization log) |
| 9 | Art: flat silhouette shapes drawn in code, savanna/desert palette; colour-blind palette (Okabe-Ito based) | Art direction recommendation accepted; zero asset licensing |
| 10 | Audio synthesized in code **and baked to WAV at dev time** | Runtime synthesis cost ~1 s at boot (measured); baked files load in ms. Also: no third-party audio |
| 11 | Backend host not chosen; two options documented (Railway, Fly.io) | Hosting is the owner's decision |
| 12 | Server cannot re-simulate runs; validation = formula consistency + bounds + integrity tag + rate limits | Honest scope; the deterministic sim and replay hash allow server-side verification later |
| 13 | Android exported as signed APK (no Gradle); AAB for Play Store needs Gradle build template | APK is enough for sideload/testing; see README "Known limitations" |
| 14 | Daily scores only on the leaderboard; free runs are local | Keeps the board fair (same seed for everyone) |
| 15 | Anonymous handle `Runner-xxxx` derived from random ID | Privacy: no names or emails ever collected |
| 16 | Replays uploaded with scores, verified structurally (hash binding), served via `GET /replay/` | Transparent leaderboard and a feature players like; no re-simulation claimed (see #12) |
| 17 | Replay transport = gzip + base64 of the int32 event stream | A 5-minute run is a few KB; works in JSON; the same bytes are what the replay hash covers |
| 18 | PWA export enabled for the web build | Installable/offline-capable shell on mobile browsers at no cost |
