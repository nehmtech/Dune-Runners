from rest_framework.throttling import SimpleRateThrottle


class RegisterThrottle(SimpleRateThrottle):
    scope = "register"

    def get_cache_key(self, request, view):
        return self.cache_format % {"scope": self.scope, "ident": self.get_ident(request)}


class ScoreThrottle(SimpleRateThrottle):
    """Per device (falls back to IP)."""

    scope = "score"

    def get_cache_key(self, request, view):
        ident = str(request.user.pk) if request.user is not None else self.get_ident(request)
        return self.cache_format % {"scope": self.scope, "ident": ident}


class ReadThrottle(SimpleRateThrottle):
    scope = "read"

    def get_cache_key(self, request, view):
        return self.cache_format % {"scope": self.scope, "ident": self.get_ident(request)}
