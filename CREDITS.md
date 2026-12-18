# Credits & licenses

## Game content
- **Art**: every visual (silhouettes, dunes, UI, icon) is drawn in code (`game/scripts/run_view.gd`, `game/scripts/ui/ui.gd`) or in `game/icon.svg`, which was written for this project. No third-party art.
- **Audio**: all sound effects and the music loop are synthesized by `game/scripts/core/sfx_synth.gd` and baked to `game/assets/audio/*.wav` with `game/tools/bake_audio.gd`. No third-party audio, nothing to license.
- **Font**: Godot's built-in default font (Open Sans, Apache License 2.0), bundled with the engine.

## Engine and tools
- [Godot Engine](https://godotengine.org) 4.8 - MIT License. (c) Juan Linietsky, Ariel Manzur and contributors. https://godotengine.org/license
- [gdtoolkit](https://github.com/Scony/godot-gdscript-toolkit) (gdlint / gdformat) - MIT License. Used in CI only.

## Backend
Django (BSD-3), Django REST framework (BSD), django-cors-headers (MIT), dj-database-url (BSD), WhiteNoise (MIT), gunicorn (MIT), psycopg (LGPL-3.0, used as an unmodified dependency), pytest and pytest-django (MIT/BSD).

## Dev-only
puppeteer-core (Apache-2.0) for the web load-time measurement script in `tools/webperf`.
