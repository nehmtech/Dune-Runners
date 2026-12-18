# Media plan (GIFs / video)

Screenshots in `docs/img/` were captured from real runs with `-- --shot=...` (see README). GIFs and video have **not** been recorded yet. Plan:

1. **Hero GIF (8 s, 960 px wide, 30 fps)**: bot-driven or hand-played mid-run with 150+ enemies, damage numbers and a dash. Record with ScreenToGif / OBS; trim to a seamless loop.
2. **Level-up GIF (4 s)**: picker opening, choosing, weapon appearing.
3. **Daily Challenge GIF (6 s)**: menu -> daily screen -> leaderboard -> play.
4. **Boss clip (10 s)** for the 60-second trailer.
5. **60-second trailer**: 5 s title, 20 s run escalation, 10 s upgrades, 10 s daily/leaderboard, 10 s boss, 5 s call to action with the itch.io URL.
Capture on the real phone with the OS screen recorder for authenticity; convert with `ffmpeg -i in.mp4 -vf "fps=24,scale=720:-1" out.gif`.
