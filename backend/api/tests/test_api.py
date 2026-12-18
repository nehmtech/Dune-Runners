import base64
import datetime
import gzip
import hashlib
import struct

import pytest
from django.core.cache import cache
from rest_framework.test import APIClient

from api import challenge as chal
from api import validation
from api.models import Device, Score


@pytest.fixture(autouse=True)
def _clear_cache():
    cache.clear()


@pytest.fixture
def client():
    return APIClient()


def make_device(client):
    r = client.post("/api/v1/register/")
    assert r.status_code == 201
    return r.json()


def auth(client, dev):
    client.credentials(HTTP_AUTHORIZATION=f"Device {dev['token']}")


def make_replay(ch, events=((0, 0, 100, 0, 0), (120, 0, 0, -50, 1), (600, 1, 2, 0, 0))):
    """Builds (replay_b64, replay_hash) exactly like the Godot client's Recorder.encode / hash_run."""
    raw = b"".join(struct.pack("<5i", *e) for e in events)
    h = hashlib.sha256(f"{ch['seed']}|{ch['modifier']}|{ch['map']}|".encode() + raw).hexdigest()
    return base64.b64encode(gzip.compress(raw)).decode(), h


def payload(dev, ch, **over):
    rep, rh = make_replay(ch)
    d = {"date": ch["date"], "seed": ch["seed"], "modifier": ch["modifier"], "map": ch["map"],
         "kills": 100, "ticks": 6000, "level": 8, "won": False, "hp_left": 0, "replay_hash": rh, "replay": rep}
    d.update(over)
    d["score"] = over.get("score", validation.expected_score(d["kills"], d["ticks"], d["level"], d["won"], d["hp_left"]))
    d["tag"] = over.get("tag", validation.integrity_tag(dev["device_id"], d["date"], d["seed"], d["score"],
                                                        d["kills"], d["ticks"], d["level"], d["replay_hash"]))
    return d


@pytest.mark.django_db
def test_register_returns_token_and_anonymous_handle(client):
    dev = make_device(client)
    assert dev["handle"].startswith("Runner-")
    stored = Device.objects.get(id=dev["device_id"])
    assert stored.token_hash != dev["token"]  # only a hash is stored


@pytest.mark.django_db
def test_daily_is_stable_and_valid(client):
    a = client.get("/api/v1/daily/").json()
    b = client.get("/api/v1/daily/").json()
    assert a == b
    assert a["modifier"] in chal.MODIFIERS and a["map"] in range(chal.MAP_COUNT)
    assert 0 <= a["seed"] < 2**31
    assert a["date"] == chal.utc_today().isoformat()


@pytest.mark.django_db
def test_daily_differs_between_days():
    a = chal.get_challenge(datetime.date(2030, 1, 1))
    b = chal.get_challenge(datetime.date(2030, 1, 2))
    assert a.seed != b.seed


@pytest.mark.django_db
def test_submit_valid_score_and_leaderboard(client):
    ch = client.get("/api/v1/daily/").json()
    dev = make_device(client)
    auth(client, dev)
    r = client.post("/api/v1/scores/", payload(dev, ch), format="json")
    assert r.status_code == 201, r.content
    board = client.get("/api/v1/leaderboard/").json()["results"]
    assert len(board) == 1 and board[0]["rank"] == 1 and board[0]["handle"] == dev["handle"]


@pytest.mark.django_db
def test_submit_requires_auth(client):
    ch = client.get("/api/v1/daily/").json()
    r = client.post("/api/v1/scores/", {"date": ch["date"]}, format="json")
    assert r.status_code == 401


@pytest.mark.django_db
def test_bad_tag_rejected(client):
    ch = client.get("/api/v1/daily/").json()
    dev = make_device(client)
    auth(client, dev)
    r = client.post("/api/v1/scores/", payload(dev, ch, tag="0" * 64), format="json")
    assert r.status_code == 400


@pytest.mark.django_db
def test_tag_bound_to_device(client):
    ch = client.get("/api/v1/daily/").json()
    dev1, dev2 = make_device(client), make_device(client)
    p = payload(dev1, ch)  # tagged for dev1
    auth(client, dev2)
    assert client.post("/api/v1/scores/", p, format="json").status_code == 400


@pytest.mark.django_db
def test_wrong_seed_rejected(client):
    ch = client.get("/api/v1/daily/").json()
    dev = make_device(client)
    auth(client, dev)
    r = client.post("/api/v1/scores/", payload(dev, ch, seed=ch["seed"] ^ 1), format="json")
    assert r.status_code == 400


@pytest.mark.django_db
@pytest.mark.parametrize("over", [
    {"kills": 5000},                 # kill rate implausible
    {"ticks": 30},                   # too short
    {"ticks": 99999},                # too long
    {"won": True, "ticks": 6000},    # win before boss
    {"level": 900, "kills": 10},     # level implausible
    {"replay_hash": "xyz"},          # bad hash
])
def test_implausible_scores_rejected(client, over):
    ch = client.get("/api/v1/daily/").json()
    dev = make_device(client)
    auth(client, dev)
    r = client.post("/api/v1/scores/", payload(dev, ch, **over), format="json")
    assert r.status_code in (400, 422), r.content
    assert Score.objects.count() == 0


@pytest.mark.django_db
def test_inflated_score_rejected(client):
    ch = client.get("/api/v1/daily/").json()
    dev = make_device(client)
    auth(client, dev)
    r = client.post("/api/v1/scores/", payload(dev, ch, score=999999), format="json")
    assert r.status_code == 422


@pytest.mark.django_db
def test_only_best_score_kept(client):
    ch = client.get("/api/v1/daily/").json()
    dev = make_device(client)
    auth(client, dev)
    assert client.post("/api/v1/scores/", payload(dev, ch, kills=100), format="json").status_code == 201
    r = client.post("/api/v1/scores/", payload(dev, ch, kills=50), format="json")
    assert r.status_code == 200 and not r.json()["improved"]
    r = client.post("/api/v1/scores/", payload(dev, ch, kills=200), format="json")
    assert r.json()["improved"]
    assert Score.objects.count() == 1 and Score.objects.get().kills == 200


@pytest.mark.django_db
def test_rate_limit(client, settings):
    ch = client.get("/api/v1/daily/").json()
    dev = make_device(client)
    auth(client, dev)
    codes = [client.post("/api/v1/scores/", payload(dev, ch), format="json").status_code for _ in range(14)]
    assert 429 in codes


@pytest.mark.django_db
def test_register_rate_limit(client):
    codes = [client.post("/api/v1/register/").status_code for _ in range(22)]
    assert codes.count(201) == 20 and 429 in codes


@pytest.mark.django_db
def test_banned_device_blocked_and_hidden(client):
    ch = client.get("/api/v1/daily/").json()
    dev = make_device(client)
    auth(client, dev)
    assert client.post("/api/v1/scores/", payload(dev, ch), format="json").status_code == 201
    Device.objects.filter(id=dev["device_id"]).update(banned=True)
    assert client.get("/api/v1/leaderboard/").json()["results"] == []
    r = client.post("/api/v1/scores/", payload(dev, ch, kills=300), format="json")
    assert r.status_code == 403


@pytest.mark.django_db
def test_around_me_and_ranking(client):
    ch = client.get("/api/v1/daily/").json()
    devs = []
    for i in range(7):
        d = make_device(client)
        auth(client, d)
        assert client.post("/api/v1/scores/", payload(d, ch, kills=10 + i * 20), format="json").status_code == 201
        devs.append(d)
    auth(client, devs[3])  # 4th lowest => rank 4 of 7
    r = client.get("/api/v1/leaderboard/around-me/?span=2").json()
    assert r["rank"] == 4
    assert [e["rank"] for e in r["results"]] == [2, 3, 4, 5, 6]
    assert [e["me"] for e in r["results"]].count(True) == 1
    top = client.get("/api/v1/leaderboard/?limit=3").json()["results"]
    assert [e["score"] for e in top] == sorted([e["score"] for e in top], reverse=True)


@pytest.mark.django_db
def test_around_me_without_score(client):
    make_device(client)
    dev = make_device(client)
    auth(client, dev)
    r = client.get("/api/v1/leaderboard/around-me/").json()
    assert r["rank"] is None and r["results"] == []


@pytest.mark.django_db
def test_old_date_rejected(client):
    ch = client.get("/api/v1/daily/").json()
    dev = make_device(client)
    auth(client, dev)
    old = (chal.utc_today() - datetime.timedelta(days=5)).isoformat()
    r = client.post("/api/v1/scores/", payload(dev, ch, date=old), format="json")
    assert r.status_code == 400


def test_score_formula_matches_client_constants():
    # Mirrors Defs.score_formula in game/scripts/sim/defs.gd (also covered by a Godot test).
    assert validation.expected_score(10, 600, 3, False, 0) == 270
    assert validation.expected_score(10, 18000, 3, True, 50) == 3100


def _submit(client, dev, ch, **over):
    auth(client, dev)
    return client.post("/api/v1/scores/", payload(dev, ch, **over), format="json")


@pytest.mark.django_db
def test_replay_stored_and_served(client):
    dev = make_device(client)
    ch = client.get("/api/v1/daily/").json()
    assert _submit(client, dev, ch).status_code == 201
    r = client.get(f"/api/v1/replay/?date={ch['date']}&rank=1")
    assert r.status_code == 200
    j = r.json()
    assert j["seed"] == ch["seed"] and j["modifier"] == ch["modifier"] and j["score"] > 0
    assert j["replay"] == make_replay(ch)[0]


@pytest.mark.django_db
def test_replay_404_when_missing_or_bad_params(client):
    ch = client.get("/api/v1/daily/").json()
    assert client.get(f"/api/v1/replay/?date={ch['date']}&rank=1").status_code == 404
    assert client.get("/api/v1/replay/?date=nope").status_code == 400
    assert client.get("/api/v1/replay/?rank=abc").status_code == 400


@pytest.mark.django_db
def test_replay_not_matching_hash_rejected(client):
    dev = make_device(client)
    ch = client.get("/api/v1/daily/").json()
    other, _ = make_replay(ch, events=((0, 0, 25, 25, 0),))
    assert _submit(client, dev, ch, replay=other).status_code == 422


@pytest.mark.django_db
@pytest.mark.parametrize("bad", ["!!!notbase64!!!", base64.b64encode(b"not gzip").decode(),
                                 base64.b64encode(gzip.compress(b"123")).decode()])
def test_malformed_replay_rejected(client, bad):
    dev = make_device(client)
    ch = client.get("/api/v1/daily/").json()
    assert _submit(client, dev, ch, replay=bad).status_code == 422


@pytest.mark.django_db
@pytest.mark.parametrize("events", [
    ((100, 0, 0, 0, 0), (50, 0, 0, 0, 0)),      # ticks go backwards
    ((0, 7, 0, 0, 0),),                          # unknown event kind
    ((0, 0, 999, 0, 0),),                        # input out of range
    ((7000, 0, 0, 0, 0),),                       # event after the run ended (ticks=6000)
])
def test_invalid_replay_structure_rejected(client, events):
    dev = make_device(client)
    ch = client.get("/api/v1/daily/").json()
    rep, rh = make_replay(ch, events)
    assert _submit(client, dev, ch, replay=rep, replay_hash=rh).status_code == 422


@pytest.mark.django_db
def test_replay_updates_with_better_score(client):
    dev = make_device(client)
    ch = client.get("/api/v1/daily/").json()
    assert _submit(client, dev, ch).status_code == 201
    rep, rh = make_replay(ch, events=((0, 0, 25, 0, 0),))
    assert _submit(client, dev, ch, kills=200, replay=rep, replay_hash=rh).status_code == 200
    assert client.get(f"/api/v1/replay/?date={ch['date']}&rank=1").json()["replay"] == rep
