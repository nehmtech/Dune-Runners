# Environment report (milestone 1)

Measured on the dev machine (Windows 11) on 2026-12-18.

| Tool | Status |
|------|--------|
| Godot | 4.8.stable.official.6b1d9928d (installed to `C:\Users\admn\tools\godot`, not in repo) |
| Export templates | 4.8.stable installed in `%APPDATA%\Godot\export_templates` |
| Python | 3.12.10 |
| gdtoolkit | installed via pip |
| JDK | Temurin 17.0.16 (Godot 4 Android needs 17) |
| Android SDK | present: build-tools 34/35/36.1, platforms 33-37, cmdline-tools, NDK |
| Docker | 29.10.1 |
| Git | 2.56.0 |
| Node | present |
| butler (itch.io) | MISSING, needed in milestone 9 (CI installs it) |
| gh CLI | MISSING (optional) |
| Xcode / Mac | NOT AVAILABLE (Windows). iOS export is prepared-only, untested |

## Milestone 1 result
Headless Web export of the placeholder scene succeeded (`build/web/index.wasm` 32,012,415 bytes uncompressed; pck 2,512 bytes). Load time not yet measured (milestone 9).