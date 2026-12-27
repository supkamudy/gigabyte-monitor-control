#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun clang -O2 -Wall -Wextra DDCTests.c -framework IOKit -framework CoreFoundation -o "$tmp/ddc-tests"
"$tmp/ddc-tests"
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 Language.swift Monitor.swift MockDDC.swift Controller.swift ModelTests.swift -o "$tmp/model-tests"
"$tmp/model-tests"

xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 Language.swift Monitor.swift MockDDC.swift Controller.swift DisplayModes.swift Theme.swift Controls.swift InteractionTests.swift -o "$tmp/interaction-tests"
"$tmp/interaction-tests"
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 Language.swift Theme.swift TypeTest.swift -o "$tmp/font-tests"
"$tmp/font-tests"
