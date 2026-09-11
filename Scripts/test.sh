#!/bin/zsh
# Runs the TilerKit unit tests with SwiftPM.
#
# With full Xcode installed, `swift test` works as-is. With only the Command Line Tools,
# Swift Testing lives outside the default search paths and the CLT ships an incomplete
# `_Testing_Foundation` cross-import overlay, so we point at the framework directory and
# disable cross-import overlays.
set -euo pipefail
cd "${0:A:h}/.."

FW="$(xcode-select -p)/Library/Developer/Frameworks"
if [[ -d "$FW/Testing.framework" ]]; then
  exec swift test \
    -Xswiftc -F -Xswiftc "$FW" \
    -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays \
    -Xlinker -F -Xlinker "$FW" \
    -Xlinker -rpath -Xlinker "$FW" \
    "$@"
else
  exec swift test "$@"
fi
