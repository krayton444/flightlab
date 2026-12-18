#!/bin/bash
# Run one scripted demo in the booted simulator and collect what it produced:
# a screen recording, a screenshot every couple of seconds, the app's event
# log and a CSV per flight.
#
#   ci/demo.sh <udid> <bundle-id> <mode> <duration-seconds> <output-dir>
set -euo pipefail

UDID=$1
BUNDLE=$2
MODE=$3
DURATION=$4
OUT=$5/$MODE
mkdir -p "$OUT/screenshots"

xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
rm -rf "$DATA/Documents/"*

xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/$MODE.mp4" &
RECORDER=$!
sleep 2

xcrun simctl launch "$UDID" "$BUNDLE" -FLDemo "$MODE"
START=$(date +%s)
i=0
while [ $(( $(date +%s) - START )) -lt "$DURATION" ]; do
  T=$(( $(date +%s) - START ))
  NAME=$(printf '%s-%03d-t%03ds.png' "$MODE" "$i" "$T")
  xcrun simctl io "$UDID" screenshot "$OUT/screenshots/$NAME" >/dev/null 2>&1 || true
  i=$((i + 1))
  sleep 1
done

kill -INT "$RECORDER" || true
wait "$RECORDER" || true
xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true

cp "$DATA/Documents/"* "$OUT/" 2>/dev/null || true
echo "--- $MODE events ---"
cat "$OUT/demo-events.txt" 2>/dev/null || echo "(no event log)"
