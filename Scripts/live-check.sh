#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 6 -package-name MacSleep -parse-as-library Sources/SleepCore/*.swift Scripts/LiveCheck.swift -o .build/live-check
exec .build/live-check "$@"
