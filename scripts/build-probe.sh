#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
app="$PWD/.build/Transcriber Audio Probe.app"
mkdir -p "$app/Contents/MacOS" "$PWD/.build/module-cache"
xcrun swiftc -swift-version 5 -O -target arm64-apple-macosx14.2 \
  -module-cache-path "$PWD/.build/module-cache" \
  -framework AppKit -framework AVFoundation -framework CoreAudio \
  prototype/AudioProbe.swift -o "$app/Contents/MacOS/AudioProbe"
cp prototype/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - --identifier local.transcriber.audio-probe "$app"
echo "$app"
