#!/usr/bin/env bash
# Imports the project, then runs every tests/test_*.gd headless. Exits 1 if any test fails,
# hangs past TEST_TIMEOUT seconds or prints a script error (a crashed test never reaches quit()).
# Usage: GODOT=/path/to/godot tests/run_all.sh   (GODOT defaults to "godot"; run from anywhere)
set -uo pipefail

GODOT="${GODOT:-godot}"
TEST_TIMEOUT="${TEST_TIMEOUT:-120}" # seconds per test; the slowest takes a few today
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

timed() {
	if command -v timeout >/dev/null 2>&1; then timeout "$TEST_TIMEOUT" "$@"; else "$@"; fi
}

"$GODOT" --version
# First import builds .godot/ (class names, autoloads, imported textures) that the tests need.
timed "$GODOT" --headless --path . --import >/dev/null 2>&1

failed=0
for test in tests/test_*.gd; do
	log="$(timed "$GODOT" --headless --path . -s "$test" 2>&1)"
	code=$?
	if [ $code -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error|Failed to load script" <<<"$log"; then
		echo "FAIL $test (exit $code)"
		echo "$log"
		failed=1
	else
		echo "ok   $test"
	fi
done
exit $failed
