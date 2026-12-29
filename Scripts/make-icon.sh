#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build Resources
swiftc -parse-as-library Scripts/Icon.swift -o .build/make-icon
.build/make-icon
/usr/bin/iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns
