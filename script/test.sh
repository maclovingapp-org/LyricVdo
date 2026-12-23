#!/bin/bash
# Runs LyricVdo's unit tests (Swift Testing): model, formats, timing, renderer,
# waveforms and export. Heavy builds go through the shared build slot when it exists.
set -euo pipefail
cd "$(dirname "$0")/../Packages/LyricVdoKit"
swift test --scratch-path "$HOME/Library/Developer/Xcode/DerivedData/LyricVdo-local/spm" "$@"
