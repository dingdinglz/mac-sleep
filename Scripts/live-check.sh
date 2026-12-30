#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/hardware
cp -R Sources/SleepCore/Resources/*.lproj .build/hardware/
swiftc -swift-version 6 -package-name MacSleep -parse-as-library Sources/SleepCore/*.swift Scripts/LiveCheck.swift -o .build/hardware/live-check
exec .build/hardware/live-check "$@"
