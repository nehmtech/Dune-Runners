from django.contrib import admin

from .models import DailyChallenge, Device, Score


@admin.action(description="Ban selected devices (removes them from leaderboards)")
def ban_devices(modeladmin, request, queryset):
    queryset.update(banned=True, ban_reason="banned via admin")


@admin.action(description="Unban selected devices")
def unban_devices(modeladmin, request, queryset):
    queryset.update(banned=False, ban_reason="")


@admin.register(Device)
class DeviceAdmin(admin.ModelAdmin):
    list_display = ("handle", "id", "banned", "created_at", "last_seen")
    list_filter = ("banned",)
    search_fields = ("handle", "id")
    readonly_fields = ("token_hash", "handle", "created_at", "last_seen")
    actions = [ban_devices, unban_devices]


@admin.action(description="Ban the devices that submitted these scores")
def ban_score_devices(modeladmin, request, queryset):
    Device.objects.filter(scores__in=queryset).update(banned=True, ban_reason="banned via score admin")


@admin.register(Score)
class ScoreAdmin(admin.ModelAdmin):
    list_display = ("device", "challenge", "score", "kills", "level", "won", "ticks", "created_at")
    list_filter = ("challenge", "won")
    ordering = ("-score",)
    actions = [ban_score_devices]


@admin.register(DailyChallenge)
class DailyChallengeAdmin(admin.ModelAdmin):
    list_display = ("date", "seed", "modifier", "map")
