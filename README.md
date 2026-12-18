# Dune Runners

A small, finished-in-scope **daily-seed arcade roguelite** for Web, Android and iOS (Godot 4.8 + GDScript), with a Django leaderboard backend. 5-minute runs, auto-attack, dash, level-up upgrade picks and a Sand Colossus at 5:00. Everyone gets the **same seed and modifier each day**, so enemy spawns and upgrade offers are identical for every player.

![menu](docs/img/menu.png)
![run](docs/img/run_dense.png)
![level-up](docs/img/levelup.png)
![touch controls on an Android emulator](docs/img/android_run_stick.png)

> Everything below marked *measured* comes from a script or run described in `docs/`. Anything not tested is listed under **Known limitations**.

## Quick start (fresh clone)
Requirements: Godot 4.8 + export templates, Python 3.12 (backend, lint), JDK 17 + Android SDK (Android build).
```
# play / edit
godot --path game                         # or open game/project.godot

# tests (unit + headless smoke) and lint
export GODOT=/path/to/godot
tools/test.sh
pip install gdtoolkit && gdlint game/scripts game/tests && gdformat --check game/scripts game/tests

# web build -> build/web (serve over HTTP; single-threaded, no special headers)
tools/export.sh web

# signed Android APK -> build/android/DuneRunners.apk
#   needs editor settings for the Android SDK + JDK 17; set ANDROID_KEYSTORE_FILE / _ALIAS / _PASSWORD
#   (without them a throwaway keystore is generated: fine for testing, not for the store)
tools/export.sh android

# backend
cd backend && pip install -r requirements.txt && DJANGO_DEBUG=1 python manage.py migrate && DJANGO_DEBUG=1 python manage.py runserver
python -m pytest -q
tools/e2e.sh                              # real Godot client <-> local Django server
```

## Controls
Keyboard WASD/arrows + Space (dash) + Esc (pause); gamepad left stick + A; touch: floating joystick on one side, big DASH button on the other (swap in Settings), safe-area aware.

## Design (see `docs/architecture.md`, `docs/decisions.md`)
- **Deterministic sim**: node-free `Sim` at fixed 60 Hz, integer-only splitmix64 RNG streams, quantized recorded inputs, replay hash. `Replay.run` re-simulates a recorded run and must produce the identical state hash (unit-tested for several seeds/modifiers; tamper test included).
- **Content (at the cap)**: 4 enemies (+ boss), 4 weapons, 10 upgrades, 2 maps, 6 daily modifiers.
- **Juice**: hit-stop, toggleable screen shake, particles, damage numbers, squash/stretch, pause menu, scene fades, procedural audio baked to WAV, 30-second contextual tutorial.
- **Accessibility**: colour-blind safe palette, shake toggle, left-handed controls, volume sliders.
- **Offline-first**: daily challenge cached; scores queued in `user://` and uploaded when possible.
- **Replays**: every run is recorded as RLE inputs (a few KB gzipped). "Watch last run" replays it in the real game scene; the server stores the best replay per device (structure-checked against the replay hash) and "Watch #1 replay" plays the day's top run. A scene-level smoke test proves a replay reproduces the recorded run.
- **Retention/sharing**: daily streak counter, "Copy result" share text, optional mobile vibration (Settings), installable PWA web export.
- **Backend**: anonymous device tokens, daily seed, validated score submission, top-N and around-me boards, rate limiting, admin bans (`docs/backend.md`).

## Measured results
| Item | Result | How / where |
|---|---|---|
| Unit tests | 17 test functions, 2430 checks pass (incl. replay round-trip, all 6 modifiers x 2 maps, fuzz invariants) + smoke test that replays a run through the real scene | `tools/test.sh` |
| Smoke test | boot -> menu -> settings -> daily (offline) -> 3600-tick bot run: no script errors | `tools/test.sh` |
| Backend tests | 34 pytest cases pass (SQLite) | `cd backend && python -m pytest` |
| Client<->server e2e | register, daily, submit, boards, offline queue + sync pass against a local server | `tools/e2e.sh` |
| Sim, 500 enemies (headless) | 116 ms/tick naive -> 5.3 ms/tick optimized (noisy machine) | `docs/optimization-log.md` |
| Render, 500 enemies, Intel UHD 620 | 13.8 -> 39 fps (early, quiet machine); ~22 fps late-session under load | `docs/optimization-log.md` |
| Realistic 5:00 bot run | up to ~420 enemies, 3.4-5.5 ms mean sim tick | `tests/bench_run.gd` |
| Web build size | wasm 32.0 MB raw; **total transfer 10.1 MB gzip-9 / 8.2 MB brotli-9** | `tools/web_sizes.py` |
| Web load (Edge, headless, software WebGL, localhost, brotli/gzip, no cache), time to menu, median of 3 | **14.6 s** unthrottled; **22.3 s** at 9 Mbps/40 ms; **56.7 s** at 1.6 Mbps/150 ms; **31.1 s** at 9 Mbps + mobile emulation + 4x CPU throttle | `node tools/webperf/measure.js` |
| Android (emulator: Android 16, x86_64, SwiftShader) | signed APK 51.5 MB (arm64 + x86_64) installs and runs; touch joystick/dash work; menu in 18.5 s engine time; no crash over 60+ s incl. music loop | `docs/optimization-log.md` #6 |
| Audio boot cost | ~0.9-1.4 s runtime synth -> 15-30 ms baked | `SFX_BUILD_MS` log |

The load times are an emulated profile in desktop Edge, **not** real mobile browsers; the 32 MB wasm is the dominant cost (a custom engine build with unused modules disabled is the known next step).

## Deployment status
- **Web**: build works. itch.io deploy is wired in CI (butler) but needs `BUTLER_API_KEY` secret and `ITCH_TARGET` variable; **no build has been uploaded**.
- **Backend**: ready (Dockerfile, compose, guide for Railway / Fly.io in `docs/backend.md`); **not deployed** (host not chosen). Set `dune/api_base` / `DUNE_API_BASE` afterwards.
- **Android**: signed APK built with a local release keystore kept **outside** the repo (`C:\Users\admn\tools\keys`, back it up). AAB for Google Play needs the Gradle build template (not done).
- **iOS**: preset and disabled CI job only (`docs/ios.md`).

## Known limitations
- **CI has never run.** The GitHub Actions jobs are written but GitHub refuses to start them: *"The job was not started because your account is locked due to a billing issue."* Fix the billing/spending-limit issue on the GitHub account, then re-run the workflow; expect to debug the Linux-only steps (Godot install, Android SDK, Postgres) since only the local Windows equivalents were run. Lint, unit/smoke tests, Web/Android export and the backend tests were all run locally.
- **Web export re-test**: after enabling the PWA option the web build exported fine (sizes in the table above) but the Edge-based load measurement could not be re-run (Edge would not launch under puppeteer on the final day); the load numbers are from the build before PWA files were added.
- **Not tested on a physical phone**, nor on real mobile browsers or iOS. The Android result is from an emulator with software rendering, so no phone FPS is claimed.
- 60 fps with 500+ enemies is **not** achieved on the test iGPU (about 22-39 fps at 500; ~80-100 fps at 250). Typical runs peak near 400 enemies.
- Server **cannot verify** runs by re-simulation; a modified client can submit a plausible fake score (see `docs/backend.md`). The integrity key ships in the game.
- Determinism is verified on one platform/binary; cross-platform float behaviour (sin/cos, wasm vs ARM) is **not** verified, which matters for server-side re-simulation: the server only structure-checks replays today, and replay playback on a different platform than the recorder could drift.
- Game balance is only checked with a bot; no human playtesting. Upgrade/enemy tuning is first-pass.
- Sim updates at a fixed 60 Hz without render interpolation (looks slightly steppy on 120 Hz screens).
- Web audio starts after the first user input (browser policy).
- Backend tests ran on SQLite locally; PostgreSQL has not been exercised (CI blocked). Docker image build was **not run locally** (Docker daemon was not running).
- No GIFs/video yet (`docs/media-plan.md`); store listing text and privacy policy are drafts (`docs/store-listing.md`, `docs/privacy-policy.md`) and need your contact details.
- No Google Play / App Store accounts or submissions.

## Credits
All art and audio are generated in-project; see `CREDITS.md`.
