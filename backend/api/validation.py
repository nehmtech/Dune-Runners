"""Server-side score validation. The server cannot re-simulate a run (see docs/backend.md), so it checks:
internal consistency (score must equal the published formula), plausibility bounds, challenge match,
and an integrity tag over the submission."""
import base64
import binascii
import gzip
import hashlib
import re
import zlib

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


MAX_REPLAY_BYTES = 4 * 1024 * 1024


def check_replay(d):
    """Structural replay verification. The server cannot re-simulate, but it can prove the uploaded event stream
    is the one the claimed hash was computed over, and that it is well-formed and consistent with the run length.
    Returns an error string or None."""
    text = d.get("replay", "")
    if text == "":
        raw = b""
    else:
        try:
            comp = base64.b64decode(text, validate=True)
            dec = zlib.decompressobj(16 + zlib.MAX_WBITS)
            raw = dec.decompress(comp, MAX_REPLAY_BYTES)
            if dec.unconsumed_tail:
                return "replay too large"
        except (binascii.Error, zlib.error, ValueError):
            return "replay is not valid gzip/base64"
    if len(raw) % 20 != 0:
        return "replay length malformed"
    n = len(raw) // 20
    vals = [int.from_bytes(raw[i * 4:i * 4 + 4], "little", signed=True) for i in range(n * 5)]
    last = 0
    for i in range(n):
        tick, kind, a, b, c = vals[i * 5:i * 5 + 5]
        if tick < last:
            return "replay ticks not ordered"
        last = tick
        if kind not in (0, 1):
            return "replay event kind invalid"
        if kind == 0 and (abs(a) > 100 or abs(b) > 100 or c not in (0, 1)):
            return "replay input out of range"
    if n and last > d["ticks"]:
        return "replay longer than run"
    expected = hashlib.sha256(f"{d['seed']}|{d['modifier']}|{d['map']}|".encode() + raw).hexdigest()
    if expected != d["replay_hash"]:
        return "replay does not match replay hash"
    return None
