#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
derived_data="${1:-/tmp/tagwerk-build}"
cd "$project_dir"
xcodebuild -quiet -project Tagwerk.xcodeproj -scheme Tagwerk -configuration Debug \
    -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$derived_data"
products="$derived_data/Build/Products/Debug"
swiftc -parse-as-library -I "$products" Tests/CloudSyncRegression.swift \
    "$products/Tagwerk.app/Contents/MacOS/Tagwerk.debug.dylib" \
    -o "$derived_data/CloudSyncRegression" \
    -Xlinker -rpath -Xlinker "$products/Tagwerk.app/Contents/MacOS"
"$derived_data/CloudSyncRegression"
