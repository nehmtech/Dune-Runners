# Device test report template

Copy this block per device/build. Fill in only what you measured.

| Field | Value |
|---|---|
| Device model / SoC / RAM | |
| OS version | |
| Build (APK/AAB, version code, commit) | |
| Boot to menu (s, stopwatch) | |
| Free Run, 5 min, average FPS (Godot `Performance.FPS` overlay or `adb shell dumpsys gfxinfo`) | |
| Worst enemy count seen / FPS then | |
| Joystick + dash usable with thumbs? | |
| Notch / safe area OK? | |
| Audio OK after backgrounding the app? | |
| Daily Challenge: fetched, submitted, leaderboard visible? | |
| Airplane mode: run -> queue -> reconnect -> synced? | |
| Crashes / notes | |

## Re-test after replays/streak/share features (Android 16 x86_64 emulator, signed release APK 51.5 MB)
- Installed with `adb install -r`; engine ready (`DUNE_READY engine_ms=9221` this run); no `SCRIPT ERROR`/crash in logcat.
- Played a free run to death on the emulator (software rendering, slow): result screen shows the new **Copy result** button; the menu then shows **Watch last run**; tapping it replayed the run in the real scene (`docs/img/android_replay.png`, replay started with a fresh HP bar, as expected).
- Not verified on device: clipboard contents, vibration (emulator has no vibrator), replay download from a deployed server.
