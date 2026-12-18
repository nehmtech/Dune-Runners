#!/usr/bin/env bash
# Starts a local backend on port 8765 (temp SQLite DB) and runs the Godot end-to-end networking test.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
DB="$(mktemp -u)-e2e.sqlite3"
export DATABASE_URL="sqlite:///$DB" DJANGO_DEBUG=1
(cd backend && python manage.py migrate --noinput >/dev/null && python manage.py runserver 127.0.0.1:8765 --noreload >/tmp/e2e-server.log 2>&1) &
SERVER=$!
for i in $(seq 1 30); do curl -fs http://127.0.0.1:8765/api/v1/health/ >/dev/null && break; sleep 0.5; done
"$GODOT" --headless --path game -s tests/net_e2e.gd -- --api=http://127.0.0.1:8765 2>&1 | grep -vE "^Godot Engine|ObjectDB|^\s*$"
code=${PIPESTATUS[0]}
kill $SERVER 2>/dev/null
if command -v taskkill >/dev/null 2>&1; then
  pid=$(netstat -ano | awk '/:8765 .*LISTENING/{print $5}' | head -1)
  [ -n "$pid" ] && taskkill //PID "$pid" //F >/dev/null 2>&1
fi
exit $code
