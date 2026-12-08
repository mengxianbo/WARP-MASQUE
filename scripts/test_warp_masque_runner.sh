#!/bin/sh
# Verify the supervisor terminates usque when the PassWall guard fails.
set -eu
RUNNER="${1:-openwrt/files/warp-masque-runner}"
TMP="$(mktemp -d)"
PID=""
cleanup() {
	[ -z "$PID" ] || { kill -TERM "$PID" 2>/dev/null || true; wait "$PID" 2>/dev/null || true; }
	rm -rf "$TMP"
}
trap cleanup EXIT HUP INT TERM

cat > "$TMP/guard" <<'GUARD'
#!/bin/sh
count=0
[ ! -f "$GUARD_COUNT" ] || count="$(cat "$GUARD_COUNT")"
count=$((count + 1))
echo "$count" > "$GUARD_COUNT"
[ "$count" -lt 3 ]
GUARD
chmod 0755 "$TMP/guard"

cat > "$TMP/mock-usque" <<'MOCK'
#!/bin/sh
echo started >> "$RUNNER_TEST_LOG"
trap 'echo stopped >> "$RUNNER_TEST_LOG"; exit 0' TERM INT
while :; do sleep 1; done
MOCK
chmod 0755 "$TMP/mock-usque"

export GUARD_COUNT="$TMP/guard-count"
export RUNNER_TEST_LOG="$TMP/events"
export WARP_MASQUE_GUARD="$TMP/guard"
sh -n "$RUNNER"
sh "$RUNNER" "$TMP/mock-usque" &
PID=$!

i=0
while [ "$i" -lt 8 ]; do
	[ -f "$RUNNER_TEST_LOG" ] && grep -q '^stopped$' "$RUNNER_TEST_LOG" && break
	sleep 1
	i=$((i + 1))
done

[ -f "$RUNNER_TEST_LOG" ] || { echo "runner never started child" >&2; exit 1; }
grep -q '^started$' "$RUNNER_TEST_LOG"
grep -q '^stopped$' "$RUNNER_TEST_LOG" || { echo "runner did not stop child after guard failure" >&2; exit 1; }

echo "PASS: runner stops proxy child when isolation guard fails"
