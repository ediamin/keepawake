#!/bin/bash
# Runs the unit tests. Command Line Tools ship the Testing macros where SwiftPM does not look for them.
set -euo pipefail
cd "$(dirname "$0")/.."
plugins="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
flags=()
[ -d "$plugins" ] && flags=(-Xswiftc -plugin-path -Xswiftc "$plugins")
swift test --scratch-path .build/test ${flags[@]+"${flags[@]}"} "$@"
