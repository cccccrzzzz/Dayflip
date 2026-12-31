#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

product="$(plutil -extract CFBundleExecutable raw Resources/Info.plist)"
minimum="$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)"
sdk="$(xcrun --sdk macosx --show-sdk-version)"
# Swift Build can stamp the deployment target as the linked SDK too, which
# makes AppKit use the compatibility appearance for system popovers.
swift build -c release -Xlinker -platform_version -Xlinker macos \
    -Xlinker "$minimum" -Xlinker "$sdk"
bin="$(swift build -c release --show-bin-path)"
versions="$(xcrun vtool -show-build "$bin/$product")"
if ! awk -v minimum="$minimum" -v sdk="$sdk" '
    $1 == "minos" { minOK = ($2 == minimum) }
    $1 == "sdk" { sdkOK = ($2 == sdk) }
    END { exit !(minOK && sdkOK) }
' <<< "$versions"; then
    printf 'Expected macOS %s and SDK %s, got\n%s\n' "$minimum" "$sdk" "$versions" >&2
    exit 1
fi
app="${DAYFLIP_OUTPUT_DIR:-$PWD/dist}/$product.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/$product" "$app/Contents/MacOS/$product"
install -m 644 Resources/Info.plist "$app/Contents/Info.plist"
install -m 644 LICENSE "$app/Contents/Resources/LICENSE"

if [[ ! -f .build/AppIcon.icns || Scripts/MakeIcon.swift -nt .build/AppIcon.icns ||
      Sources/FlipClock/DialDigits.swift -nt .build/AppIcon.icns ]]; then
    swiftc -parse-as-library Scripts/MakeIcon.swift Sources/FlipClock/DialDigits.swift -o .build/MakeIcon
    .build/MakeIcon .build/AppIcon.iconset
    iconutil -c icns .build/AppIcon.iconset --output .build/AppIcon.icns
fi
install -m 644 .build/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
plutil -lint "$app/Contents/Info.plist"
# Keep local build paths and private symbols out of the distribution.
strip -x "$app/Contents/MacOS/$product"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
