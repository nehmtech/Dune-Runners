"""Daily challenge generation. Seeds derive from an HMAC of the date, so they are unpredictable
ahead of time but reproducible; the chosen values are persisted so they never change after publish."""
import datetime
import hashlib
import hmac

from django.conf import settings

from .models import DailyChallenge

# Must match Defs.MOD_IDS in the game client (excluding "none") and the number of Defs.MAPS.
MODIFIERS = ["fast_enemies", "double_xp", "swarm", "glass_cannon", "tanky"]
MAP_COUNT = 2


def utc_today() -> datetime.date:
    return datetime.datetime.now(datetime.timezone.utc).date()


def get_challenge(date: datetime.date) -> DailyChallenge:
    existing = DailyChallenge.objects.filter(date=date).first()
    if existing:
        return existing
    digest = hmac.new(settings.SECRET_KEY.encode(), date.isoformat().encode(), hashlib.sha256).digest()
    seed = int.from_bytes(digest[:4], "big") & 0x7FFFFFFF
    obj, _ = DailyChallenge.objects.get_or_create(
        date=date,
        defaults={"seed": seed, "modifier": MODIFIERS[digest[4] % len(MODIFIERS)], "map": digest[5] % MAP_COUNT},
    )
    return obj
