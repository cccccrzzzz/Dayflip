#!/bin/bash
# Render the README gallery with the app's own ClockView, without capturing the desktop.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p .build
work="$(mktemp -d "$PWD/.build/dayflip-gallery.XXXXXX")"
trap 'rm -r "$work"' EXIT
out="Docs/Screenshots"

FLIPCLOCK_PREVIEWS="$work/faces" swift test \
    --filter ClockStyleTests.testAllStylesUseOnlyActiveTilesAndRenderTimeAndDate
swiftc -parse-as-library Scripts/MakeIcon.swift Sources/FlipClock/DialDigits.swift \
    -o "$work/MakeIcon"
"$work/MakeIcon" "$work/AppIcon.iconset"

mkdir -p "$out"
for image in "$work"/faces/style-*.png; do
    install -m 644 "$image" "$out/${image##*/style-}"
done
install -m 644 "$work/AppIcon.iconset/icon_256x256.png" "$out/icon.png"
