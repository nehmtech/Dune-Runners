from rest_framework import serializers


class ScoreSubmitSerializer(serializers.Serializer):
    date = serializers.DateField()
    seed = serializers.IntegerField(min_value=0)
    modifier = serializers.CharField(max_length=32)
    map = serializers.IntegerField(min_value=0, max_value=16)
    score = serializers.IntegerField(min_value=0, max_value=1_000_000)
    kills = serializers.IntegerField(min_value=0, max_value=100_000)
    ticks = serializers.IntegerField(min_value=0, max_value=1_000_000)
    level = serializers.IntegerField(min_value=1, max_value=1000)
    won = serializers.BooleanField()
    hp_left = serializers.IntegerField(min_value=0, max_value=100_000)
    replay_hash = serializers.CharField(max_length=64)
    tag = serializers.CharField(max_length=64)
    replay = serializers.CharField(max_length=200_000, allow_blank=True)
