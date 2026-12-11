#!/bin/zsh
# Builds Shadespace in Release, replaces the copy in /Applications and opens it.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet
xcodebuild -project Shadespace.xcodeproj -scheme Shadespace -configuration Release \
  -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build build -quiet

app="build/Build/Products/Release/Shadespace.app"
pkill -x Shadespace || true
sleep 1
rm -rf /Applications/Shadespace.app
cp -R "$app" /Applications/
open /Applications/Shadespace.app
echo "Shadespace installed in /Applications"
