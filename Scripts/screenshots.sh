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
    # CALayer.render cannot capture the window server's Liquid Glass pass.
    # Keep the native window capture when regenerating the offline images.
    if [[ "${image##*/}" == style-glass.png ]]; then
        if [[ -n "${DAYFLIP_GLASS_SCREENSHOT:-}" ]]; then
            install -m 644 "$DAYFLIP_GLASS_SCREENSHOT" "$out/glass.png"
            continue
        elif [[ -f "$out/glass.png" ]]; then
            continue
        fi
    fi
    install -m 644 "$image" "$out/${image##*/style-}"
done
install -m 644 "$work/AppIcon.iconset/icon_256x256.png" "$out/icon.png"
