#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/module-cache
xcrun swiftc -swift-version 5 -module-cache-path .build/module-cache -lz \
  app/Sources/Localization.swift app/Sources/SpeechProtocol.swift app/Tests/ProtocolTests.swift -o .build/ProtocolTests
.build/ProtocolTests

xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.2 -module-cache-path .build/module-cache -lz \
  -framework AppKit -framework AVFoundation -framework CoreAudio \
  app/Sources/{Localization,SpeechProtocol,SpeechCoordinator,Recording,RecordingPlayer,FileTranscriber,SessionHistory,TranscriberModel}.swift \
  app/Tests/{RecordingFixtures,RecordingTests}.swift -o .build/RecordingTests
.build/RecordingTests
