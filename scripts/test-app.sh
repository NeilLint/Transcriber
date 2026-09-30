#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/module-cache
xcrun swiftc -swift-version 5 -module-cache-path .build/module-cache -lz \
  app/Sources/Localization.swift app/Sources/SpeechProtocol.swift app/Tests/ProtocolTests.swift -o .build/ProtocolTests
.build/ProtocolTests "$@"
