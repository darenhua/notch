#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
xcodebuild -quiet -project Cue.xcodeproj -scheme Cue -configuration Debug \
  -derivedDataPath .build -destination "platform=macOS,arch=$(uname -m)" build
CUE_MOCK_HOST="$PWD/Tests/MockHost.py" .build/Build/Products/Debug/Cue.app/Contents/MacOS/Cue --check
