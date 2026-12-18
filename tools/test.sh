#!/usr/bin/env bash
# Runs the Godot unit tests and the headless smoke test. GODOT must point at the Godot 4.8 binary.
set -u
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/../game"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

echo "== unit tests =="
out=$("$GODOT" --headless --path . -s tests/run_tests.gd 2>&1); code=$?
echo "$out" | grep -E "PASS|FAIL|RESULT|^\s+-" 
if [ $code -ne 0 ] || echo "$out" | grep -qE "SCRIPT ERROR|^ERROR"; then echo "unit tests FAILED"; exit 1; fi

echo "== smoke test (boot -> menu -> settings -> daily -> 60s bot run) =="
out=$("$GODOT" --headless --path . -- --smoke 2>&1); code=$?
echo "$out" | grep -E "SMOKE_OK|REPLAY_SMOKE|ERROR|WARNING" || true
if [ $code -ne 0 ] || ! echo "$out" | grep -q REPLAY_SMOKE_OK || echo "$out" | grep -qE "SCRIPT ERROR|^ERROR"; then
  echo "$out" | tail -30; echo "smoke test FAILED"; exit 1
fi
echo "ALL GODOT TESTS PASSED"
