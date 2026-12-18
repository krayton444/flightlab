#!/bin/bash
# Create and boot an iPad simulator for the demo run. Prefers the 9th-gen iPad
# (the device the game is for) on the newest installed iOS runtime.
# Prints `udid=...` on stdout for $GITHUB_OUTPUT; everything else goes to stderr.
set -euo pipefail

read -r RUNTIME DEVICE_TYPE < <(xcrun simctl list -j | python3 -c '
import json, sys
data = json.load(sys.stdin)
runtimes = [r for r in data["runtimes"]
            if r.get("isAvailable") and r["name"].startswith("iOS")]
runtimes.sort(key=lambda r: [int(p) for p in r["version"].split(".")])
runtime = runtimes[-1]
supported = [d["identifier"] for d in runtime.get("supportedDeviceTypes", [])] or \
            [d["identifier"] for d in data["devicetypes"]]
preferred = ["iPad-9th-generation", "iPad-10th-generation", "iPad-A16"]
pick = next((s for p in preferred for s in supported if s.endswith(p)), None)
pick = pick or next(s for s in supported if ".iPad" in s)
print(runtime["identifier"], pick)
')

echo "runtime: $RUNTIME" >&2
echo "device type: $DEVICE_TYPE" >&2
UDID=$(xcrun simctl create "FlightLab iPad" "$DEVICE_TYPE" "$RUNTIME")
xcrun simctl boot "$UDID" >&2
xcrun simctl bootstatus "$UDID" -b >&2
echo "udid=$UDID"
