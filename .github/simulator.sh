#!/bin/bash
#
# Creates a simulator of the given model for a CI job and prints its UDID:
#
#   .github/simulator.sh "iPhone 13 Pro"
#
# It gets the newest installed iOS that runs on that model. Next to the general versions of iOS,
# Xcode can come with one that was made for a single new model.

set -euo pipefail

MODEL="$1"
RUNTIME="$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
model = sys.argv[1]
fitting = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]
           and any(t["name"] == model for t in r["supportedDeviceTypes"])]
if not fitting:
    sys.exit(f"no installed iOS runs on this model: {model}")
# of two with the same version, the general one has the shorter name
newest = max(fitting, key=lambda r: ([int(n) for n in r["version"].split(".")], -len(r["identifier"])))
print(newest["identifier"])' "$MODEL")"
echo "simulator: $MODEL, $RUNTIME" >&2
xcrun simctl create "$MODEL" "$MODEL" "$RUNTIME"
