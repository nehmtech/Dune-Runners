import datetime

from django.db.models import Q
from rest_framework import status
from rest_framework.decorators import api_view, authentication_classes, permission_classes, throttle_classes
from rest_framework.response import Response

from . import challenge as chal
from . import validation
from .models import DailyChallenge, Device, Score
from .serializers import ScoreSubmitSerializer
from .throttles import ReadThrottle, RegisterThrottle, ScoreThrottle


def _require_device(request):
    if not isinstance(request.user, Device):
        return Response({"detail": "Authentication required."}, status=status.HTTP_401_UNAUTHORIZED)
    return None


def _date_param(request):
    raw = request.query_params.get("date")
    if not raw:
        return chal.utc_today()
    try:
        return datetime.date.fromisoformat(raw)
    except ValueError:
        return None


@api_view(["POST"])
@authentication_classes([])
@throttle_classes([RegisterThrottle])
def register(request):
    device, token = Device.register()
    return Response({"device_id": str(device.id), "token": token, "handle": device.handle}, status=201)


@api_view(["GET"])
@authentication_classes([])
@throttle_classes([ReadThrottle])
def daily(request):
    c = chal.get_challenge(chal.utc_today())
    return Response({"date": c.date.isoformat(), "seed": c.seed, "modifier": c.modifier, "map": c.map})


@api_view(["POST"])
@throttle_classes([ScoreThrottle])
def submit_score(request):
    denied = _require_device(request)
    if denied:
        return denied
    ser = ScoreSubmitSerializer(data=request.data)
    ser.is_valid(raise_exception=True)
    d = ser.validated_data
    today = chal.utc_today()
    # accept today, or yesterday (a run that started before UTC midnight)
    if d["date"] not in (today, today - datetime.timedelta(days=1)):
        return Response({"detail": "Challenge date is not current."}, status=status.HTTP_400_BAD_REQUEST)
    c = chal.get_challenge(d["date"])
    if (d["seed"], d["modifier"], d["map"]) != (c.seed, c.modifier, c.map):
        return Response({"detail": "Seed/modifier/map do not match the daily challenge."}, status=400)
    expected_tag = validation.integrity_tag(request.user.id, d["date"].isoformat(), d["seed"], d["score"],
                                            d["kills"], d["ticks"], d["level"], d["replay_hash"])
    if d["tag"] != expected_tag:
        return Response({"detail": "Integrity tag mismatch."}, status=400)
    err = validation.check_plausibility(d)
    if err:
        return Response({"detail": err}, status=422)
    err = validation.check_replay(d)
    if err:
        return Response({"detail": err}, status=422)
    obj, created = Score.objects.get_or_create(
        device=request.user, challenge=c,
        defaults=dict(score=d["score"], kills=d["kills"], ticks=d["ticks"], level=d["level"], won=d["won"],
                      hp_left=d["hp_left"], replay_hash=d["replay_hash"], replay=d["replay"]))
    improved = created
    if not created and d["score"] > obj.score:
        for f in ("score", "kills", "ticks", "level", "won", "hp_left", "replay_hash", "replay"):
            setattr(obj, f, d[f])
        obj.save()
        improved = True
    return Response({"accepted": True, "improved": improved, "best": obj.score}, status=201 if created else 200)


def _board(c):
    return Score.objects.filter(challenge=c, device__banned=False).select_related("device")


def _rank_of(c, s):
    higher = _board(c).filter(Q(score__gt=s.score) | Q(score=s.score, created_at__lt=s.created_at)).count()
    return higher + 1


def _row(rank, s, me_id=None):
    return {"rank": rank, "handle": s.device.handle, "score": s.score, "kills": s.kills, "level": s.level,
            "won": s.won, "me": me_id is not None and s.device_id == me_id}


@api_view(["GET"])
@authentication_classes([])
@throttle_classes([ReadThrottle])
def leaderboard(request):
    date = _date_param(request)
    if date is None:
        return Response({"detail": "Bad date."}, status=400)
    try:
        limit = max(1, min(100, int(request.query_params.get("limit", 50))))
    except ValueError:
        limit = 50
    c = DailyChallenge.objects.filter(date=date).first()
    if c is None:
        return Response({"date": date.isoformat(), "results": []})
    rows = _board(c).order_by("-score", "created_at")[:limit]
    return Response({"date": date.isoformat(), "results": [_row(i + 1, s) for i, s in enumerate(rows)]})


@api_view(["GET"])
@throttle_classes([ReadThrottle])
def around_me(request):
    denied = _require_device(request)
    if denied:
        return denied
    date = _date_param(request)
    if date is None:
        return Response({"detail": "Bad date."}, status=400)
    try:
        span = max(1, min(25, int(request.query_params.get("span", 5))))
    except ValueError:
        span = 5
    c = DailyChallenge.objects.filter(date=date).first()
    mine = Score.objects.filter(challenge=c, device=request.user).first() if c else None
    if mine is None:
        return Response({"date": date.isoformat(), "rank": None, "results": []})
    rank = _rank_of(c, mine)
    start = max(0, rank - 1 - span)
    rows = list(_board(c).order_by("-score", "created_at")[start:rank + span])
    return Response({"date": date.isoformat(), "rank": rank,
                     "results": [_row(start + i + 1, s, request.user.id) for i, s in enumerate(rows)]})


@api_view(["GET"])
@authentication_classes([])
@throttle_classes([ReadThrottle])
def replay(request):
    """The replay of the score at a given rank (default: #1) so anyone can watch how the top run was played."""
    date = _date_param(request)
    if date is None:
        return Response({"detail": "Bad date."}, status=400)
    try:
        rank = max(1, min(100, int(request.query_params.get("rank", 1))))
    except ValueError:
        return Response({"detail": "Bad rank."}, status=400)
    c = DailyChallenge.objects.filter(date=date).first()
    rows = list(_board(c).order_by("-score", "created_at")[rank - 1:rank]) if c else []
    if not rows or not rows[0].replay:
        return Response({"detail": "No replay."}, status=404)
    s = rows[0]
    return Response({"date": date.isoformat(), "rank": rank, "handle": s.device.handle, "score": s.score,
                     "seed": c.seed, "modifier": c.modifier, "map": c.map, "replay": s.replay})


@api_view(["GET"])
@authentication_classes([])
@permission_classes([])
def health(request):
    return Response({"status": "ok", "service": "dune-runners"})
