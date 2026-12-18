# Backend (Django + DRF)

## Endpoints (`/api/v1/`)
| Method | Path | Auth | Purpose |
|---|---|---|---|
| POST | `register/` | none | Create an anonymous device. Returns `{device_id, token, handle}`. Token shown once; only its SHA-256 is stored. |
| GET | `daily/` | none | Today's (UTC) challenge `{date, seed, modifier, map}`. Derived from an HMAC of the date with the server secret and persisted on first request. |
| POST | `scores/` | `Authorization: Device <token>` | Submit a finished daily run. Best score per device per day is kept. |
| GET | `leaderboard/?date=&limit=` | none | Top-N (default 50, max 100). Banned devices are excluded. |
| GET | `leaderboard/around-me/?date=&span=` | device | Rank of the caller and `span` entries above/below. |
| GET | `replay/?date=&rank=` | none | Replay of the score at a rank (default #1): `{rank, handle, score, seed, modifier, map, replay}`; 404 if none. The client plays it back in the real game scene ("Watch #1 replay"). |
| GET | `health/` | none | Liveness check. |

## Score validation (what the server can and cannot prove)
The server does **not** re-simulate runs. It enforces:
1. challenge match: date is today or yesterday (UTC grace), and seed/modifier/map equal the stored challenge;
2. **score consistency**: `score == kills*10 + (ticks//60)*2 + level*50 (+ 2000 + hp_left*5 if won)`;
3. plausibility bounds: 60 <= ticks <= 23,400; wins only at >= 18,000 ticks; kills <= 30/s + 60; level bounds; HP bounds; 64-hex replay hash;
4. an **integrity tag** `sha256(device|date|seed|score|kills|ticks|level|replay_hash|CLIENT_KEY)`. `CLIENT_KEY` ships inside the game, so a determined attacker can extract it: this stops casual tampering and scripted POSTs with edited numbers, not reverse engineers;
5. **replay structure check** (`check_replay`): the uploaded replay (base64 -> gzip -> little-endian int32 events, 5 ints each) must decompress (4 MiB cap), have a length divisible by 20, ordered ticks, valid event kinds and input ranges, no events after the run ended, and `sha256("seed|modifier|map|" + raw_events)` must equal the submitted `replay_hash`. So the stored replay is provably the one the tag/hash committed to;
6. rate limits (DRF throttles): 20 registrations/hour/IP, 12 score posts/minute/device, 120 reads/minute/IP;
7. bans: Django admin -> Devices -> "Ban selected devices" (or Scores -> "Ban the devices that submitted these scores"). Banned devices get 403 and vanish from boards.

Replays make the board *auditable*: anyone can watch the #1 run, and a server-side re-simulation can be added later (see limitations on cross-platform float determinism).

Known gap: a modified client can still submit a *plausible* fake run. Closing it requires server-side re-simulation (port `Sim` to Python or run Godot headless for verification) - the replay hash and the deterministic sim were designed to allow that later.

## Local development
```
cd backend
pip install -r requirements.txt
set DJANGO_DEBUG=1            # PowerShell: $env:DJANGO_DEBUG=1
python manage.py migrate
python manage.py createsuperuser
python manage.py runserver
python -m pytest -q           # 34 tests
```

## Docker
```
cd backend
docker compose up --build     # api on :8000 + postgres
```
The image runs `migrate` then gunicorn on `$PORT`. Required env: `DJANGO_SECRET_KEY`, `DJANGO_ALLOWED_HOSTS`, `DATABASE_URL`. See `backend/.env.example`.

## Deployment guide - two cheap options (you choose)
Both give you HTTPS, which the web build requires (browsers block `http://` API calls from an `https://` page).

### Option A - Railway (simplest, usage-based)
1. Push the repo to GitHub. In Railway: New Project -> Deploy from GitHub -> select the repo, set **Root Directory** to `backend` (it builds the Dockerfile).
2. Add the **PostgreSQL** plugin; Railway injects `DATABASE_URL`.
3. Set variables: `DJANGO_SECRET_KEY` (long random), `DJANGO_ALLOWED_HOSTS=<your-app>.up.railway.app`, `DJANGO_CSRF_TRUSTED_ORIGINS=https://<your-app>.up.railway.app`.
4. Generate a domain; open `https://<domain>/api/v1/daily/` to verify. Create an admin: `railway run python manage.py createsuperuser`.
Pricing is usage based with a small recurring minimum; check Railway's current pricing page.

### Option B - Fly.io (cheap, always-on small VM)
1. `fly launch --no-deploy` inside `backend/` (accept the Dockerfile; internal port 8000).
2. `fly postgres create` (or Fly's managed Postgres) and `fly postgres attach`; this sets `DATABASE_URL`.
3. `fly secrets set DJANGO_SECRET_KEY=... DJANGO_ALLOWED_HOSTS=<app>.fly.dev DJANGO_CSRF_TRUSTED_ORIGINS=https://<app>.fly.dev`
4. `fly deploy`, then `fly ssh console -C "python manage.py createsuperuser"`.
Check Fly.io's current pricing for the smallest shared-CPU machine plus a small Postgres.

(Free alternative for a portfolio demo: Render free web service + a free Postgres - expect cold starts after idle; the game handles that because it plays offline and syncs later.)

### After deploying
- Point the game at it: web build - set `DUNE_API_BASE` in CI (replaces `__DUNE_API_BASE__` in `index.html`) or use `?api=https://host`; Android/iOS - set `dune/api_base` in `game/project.godot` before exporting.
- Tighten CORS if you like (`CORS_ALLOW_ALL=0` and list the itch.io origin in `settings.py`); the API uses token headers, not cookies.
- Set a log-retention period at the host (see the privacy policy).
- Back up the database; leaderboards are the only data.

## Status
Tested locally: 34 pytest cases (SQLite) and a Godot end-to-end test against a local server (`tools/e2e.sh`). **Not yet tested against a deployed host or PostgreSQL**: CI runs the backend tests on PostgreSQL once GitHub Actions executes; no host has been chosen.
