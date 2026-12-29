#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
bin="$(swift build -c release --show-bin-path)"
product="$(plutil -extract CFBundleExecutable raw Resources/Info.plist)"
app="${DAYFLIP_OUTPUT_DIR:-$PWD/dist}/$product.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/$product" "$app/Contents/MacOS/$product"
install -m 644 Resources/Info.plist "$app/Contents/Info.plist"

if [[ ! -f .build/AppIcon.icns || Scripts/MakeIcon.swift -nt .build/AppIcon.icns ||
      Sources/FlipClock/DialDigits.swift -nt .build/AppIcon.icns ]]; then
    swiftc -parse-as-library Scripts/MakeIcon.swift Sources/FlipClock/DialDigits.swift -o .build/MakeIcon
    .build/MakeIcon .build/AppIcon.iconset
    iconutil -c icns .build/AppIcon.iconset --output .build/AppIcon.icns
fi
install -m 644 .build/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
