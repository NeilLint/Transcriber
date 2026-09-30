#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
app="$PWD/.build/Transcriber.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$PWD/.build/module-cache"
# No keys, .env files, Python runtime, or test recordings are bundled.
xcrun swiftc -swift-version 5 -O -target arm64-apple-macosx14.2 \
  -module-cache-path "$PWD/.build/module-cache" \
  -framework AppKit -framework SwiftUI -framework AVFoundation -framework CoreAudio \
  -framework Security -lz app/Sources/*.swift -o "$app/Contents/MacOS/Transcriber"
cp app/Info.plist "$app/Contents/Info.plist"
if [[ -f app/Resources/AppIcon.icns ]]; then
  cp app/Resources/AppIcon.icns "$app/Contents/Resources/"
fi
for localization in app/Resources/*.lproj; do
  ditto "$localization" "$app/Contents/Resources/$(basename "$localization")"
done
codesign --force --sign - --identifier local.transcriber.desktop "$app"
echo "$app"
