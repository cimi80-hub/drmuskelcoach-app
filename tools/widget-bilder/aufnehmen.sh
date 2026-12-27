#!/bin/bash
# Zeigt die echten Widget-Ansichten im iPhone-Simulator und nimmt sie auf (macOS mit Xcode). Aufruf: aufnehmen.sh <Zielordner>
set -euo pipefail
OUT=$1; HIER=$(cd "$(dirname "$0")" && pwd); QUELLE="$HIER/../../scripts/widget"
T=$(mktemp -d); APP="$T/Demo.app"; ID=com.drmuskelcoach.widgetbilder
mkdir -p "$OUT" "$APP"
cat > "$T/rechte.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>
<key>application-identifier</key><string>TEST.$ID</string><key>keychain-access-groups</key><array><string>TEST.$ID</string></array>
</dict></plist>
P
xcrun --sdk iphonesimulator swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-ios17.0-simulator" -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  "$QUELLE/WidgetData.swift" "$QUELLE/WidgetViews.swift" "$QUELLE/WidgetIntents.swift" "$HIER/../../plugins/watch-bridge/ios/Sources/WatchBridgePlugin/SharedStore.swift" "$HIER/Demo.swift" \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker "$T/rechte.plist" -o "$APP/Demo"
xcrun actool "$QUELLE/Assets.xcassets" --compile "$APP" --platform iphonesimulator --minimum-deployment-target 17.0 >/dev/null
cp -R "$QUELLE"/*.lproj "$APP/"
cat > "$APP/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$ID</string><key>CFBundleExecutable</key><string>Demo</string>
<key>CFBundleName</key><string>Demo</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string><key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>17.0</string><key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>CFBundleSupportedPlatforms</key><array><string>iPhoneSimulator</string></array><key>UILaunchScreen</key><dict/>
</dict></plist>
P
codesign -s - -f "$APP"
DEV=$(xcrun simctl list devices available | grep -E 'iPhone .*Pro Max' | tail -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl bootstatus "$DEV" -b
xcrun simctl install "$DEV" "$APP"
for S in heute lang; do
  xcrun simctl terminate "$DEV" "$ID" 2>/dev/null || true
  SIMCTL_CHILD_SZENE=$S xcrun simctl launch "$DEV" "$ID" -AppleLanguages "(de)" >/dev/null
  sleep 12
  xcrun simctl io "$DEV" screenshot --type=png "$OUT/$S.png"
done
