from rest_framework import exceptions
from rest_framework.authentication import BaseAuthentication

from .models import Device


class DeviceTokenAuthentication(BaseAuthentication):
    """Header: `Authorization: Device <token>`. Banned devices are rejected with 403."""

    keyword = "Device"

    def authenticate(self, request):
        header = request.headers.get("Authorization", "")
        if not header:
            return None
        parts = header.split()
        if len(parts) != 2 or parts[0] != self.keyword:
            raise exceptions.AuthenticationFailed("Malformed Authorization header.")
        try:
            device = Device.objects.get(token_hash=Device.hash_token(parts[1]))
        except Device.DoesNotExist:
            raise exceptions.AuthenticationFailed("Invalid token.")
        if device.banned:
            raise exceptions.PermissionDenied("This device is banned.")
        device.save(update_fields=["last_seen"])
        return (device, device)

    def authenticate_header(self, request):
        return self.keyword
