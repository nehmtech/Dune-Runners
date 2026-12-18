import hashlib
import secrets
import uuid

from django.db import models


class Device(models.Model):
    """An anonymous install. Holds only a random id and a hash of its token: no personal data."""

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    token_hash = models.CharField(max_length=64, unique=True, editable=False)
    handle = models.CharField(max_length=16, editable=False)
    created_at = models.DateTimeField(auto_now_add=True)
    last_seen = models.DateTimeField(auto_now=True)
    banned = models.BooleanField(default=False)
    ban_reason = models.CharField(max_length=200, blank=True)

    def __str__(self):
        return f"{self.handle} ({self.id})"

    @staticmethod
    def hash_token(token: str) -> str:
        return hashlib.sha256(token.encode()).hexdigest()

    @classmethod
    def register(cls):
        token = secrets.token_urlsafe(32)
        dev_id = uuid.uuid4()
        handle = "Runner-" + hashlib.sha256(dev_id.bytes).hexdigest()[:4]
        dev = cls.objects.create(id=dev_id, token_hash=cls.hash_token(token), handle=handle)
        return dev, token


class DailyChallenge(models.Model):
    date = models.DateField(unique=True)
    seed = models.PositiveIntegerField()
    modifier = models.CharField(max_length=32)
    map = models.PositiveSmallIntegerField()

    def __str__(self):
        return f"{self.date} seed={self.seed} {self.modifier}"


class Score(models.Model):
    device = models.ForeignKey(Device, on_delete=models.CASCADE, related_name="scores")
    challenge = models.ForeignKey(DailyChallenge, on_delete=models.CASCADE, related_name="scores")
    score = models.PositiveIntegerField()
    kills = models.PositiveIntegerField()
    ticks = models.PositiveIntegerField()
    level = models.PositiveIntegerField()
    won = models.BooleanField(default=False)
    hp_left = models.PositiveIntegerField(default=0)
    replay_hash = models.CharField(max_length=64)
    replay = models.TextField(blank=True, default="")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["device", "challenge"], name="one_score_per_device_per_day")]
        indexes = [models.Index(fields=["challenge", "-score", "created_at"])]

    def __str__(self):
        return f"{self.device.handle} {self.score}"
