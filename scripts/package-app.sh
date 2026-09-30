#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
if [[ ! -x .build/Transcriber.app/Contents/MacOS/Transcriber ]]; then
  echo "Build first: zsh scripts/build-app.sh" >&2
  exit 1
fi
mkdir -p dist
ditto .build/Transcriber.app dist/Transcriber.app
codesign --verify --deep --strict dist/Transcriber.app
ditto -c -k --sequesterRsrc --keepParent dist/Transcriber.app dist/Transcriber.zip
echo "$PWD/dist/Transcriber.app"
