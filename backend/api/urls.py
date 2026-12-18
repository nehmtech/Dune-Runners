from django.urls import path

from . import views

urlpatterns = [
    path("register/", views.register),
    path("daily/", views.daily),
    path("scores/", views.submit_score),
    path("leaderboard/", views.leaderboard),
    path("leaderboard/around-me/", views.around_me),
    path("replay/", views.replay),
    path("health/", views.health),
]
