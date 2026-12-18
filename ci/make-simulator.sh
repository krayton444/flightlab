#!/bin/bash
# Create and boot a simulator for the demo run, on the newest installed iOS
# runtime.
#
#   ci/make-simulator.sh [ipad|iphone]
#
# ipad (the default) prefers the 9th-gen iPad, the device the game is for.
# iphone prefers the iPhone 16 Pro, the phone it is played on, which has the
# Dynamic Island cutout.
# Prints `udid=...` on stdout for $GITHUB_OUTPUT; everything else goes to stderr.
set -euo pipefail

KIND=${1:-ipad}

read -r RUNTIME DEVICE_TYPE < <(xcrun simctl list -j | KIND="$KIND" python3 -c '
import json, os, sys
kind = os.environ["KIND"]
data = json.load(sys.stdin)
runtimes = [r for r in data["runtimes"]
            if r.get("isAvailable") and r["name"].startswith("iOS")]
runtimes.sort(key=lambda r: [int(p) for p in r["version"].split(".")])
runtime = runtimes[-1]
supported = [d["identifier"] for d in runtime.get("supportedDeviceTypes", [])] or \
            [d["identifier"] for d in data["devicetypes"]]
if kind == "iphone":
    preferred = ["iPhone-16-Pro", "iPhone-17-Pro", "iPhone-15-Pro"]
    family = ".iPhone"
else:
    preferred = ["iPad-9th-generation", "iPad-10th-generation", "iPad-A16"]
    family = ".iPad"
pick = next((s for p in preferred for s in supported if s.endswith(p)), None)
pick = pick or next(s for s in supported if family in s)
print(runtime["identifier"], pick)
')

echo "runtime: $RUNTIME" >&2
echo "device type: $DEVICE_TYPE" >&2
UDID=$(xcrun simctl create "FlightLab $KIND" "$DEVICE_TYPE" "$RUNTIME")
xcrun simctl boot "$UDID" >&2
xcrun simctl bootstatus "$UDID" -b >&2
echo "udid=$UDID"
