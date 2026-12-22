#!/usr/bin/env bash
# Checks the animation's engine and records a scripted run, with any Swift toolchain (no Xcode).
#   SWIFTC=/path/to/swiftc tools/engine/run.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build
"${SWIFTC:-swiftc}" -O -swift-version 5 Palfrey/Engine/*.swift tools/engine/main.swift -o build/engine
build/engine Palfrey/Resources build/run.json
