"""Server-side score validation. The server cannot re-simulate a run (see docs/backend.md), so it checks:
internal consistency (score must equal the published formula), plausibility bounds, challenge match,
and an integrity tag over the submission."""
import hashlib
import re

from django.conf import settings

BOSS_TICK = 18000
MAX_TICK = 18000 + 5400
MIN_TICK = 60
HEX64 = re.compile(r"^[0-9a-f]{64}$")


def expected_score(kills, ticks, level, won, hp_left):
    s = kills * 10 + (ticks // 60) * 2 + level * 50
    if won:
        s += 2000 + hp_left * 5
    return s


def integrity_tag(device_id, date, seed, score, kills, ticks, level, replay_hash):
    raw = f"{device_id}|{date}|{seed}|{score}|{kills}|{ticks}|{level}|{replay_hash}|{settings.CLIENT_KEY}"
    return hashlib.sha256(raw.encode()).hexdigest()


def check_plausibility(d):
    """Returns an error string or None."""
    ticks, kills, level, score = d["ticks"], d["kills"], d["level"], d["score"]
    if not (MIN_TICK <= ticks <= MAX_TICK):
        return "ticks out of range"
    if d["won"] and ticks < BOSS_TICK:
        return "cannot win before the boss spawns"
    if not d["won"] and d["hp_left"] != 0 and ticks < MAX_TICK:
        return "run ended with hp left but not won"
    seconds = ticks / 60
    if kills > seconds * 30 + 60:
        return "kill rate implausible"
    if level < 1 or level > 1 + kills + 5 or level > 80:
        return "level implausible"
    if d["hp_left"] > 400:
        return "hp implausible"
    if score != expected_score(kills, ticks, level, d["won"], d["hp_left"]):
        return "score does not match run stats"
    if not HEX64.match(d["replay_hash"]):
        return "bad replay hash"
    return None
