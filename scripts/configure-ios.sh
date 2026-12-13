#!/usr/bin/env bash
# Richtet das (bei jedem Build neu erzeugte) iOS-Projekt ein:
# Texte für Berechtigungen, HealthKit-Berechtigung, App-Name.
set -euo pipefail
APP=ios/App/App
PL="$APP/Info.plist"
pb() { /usr/libexec/PlistBuddy -c "$1" "$PL" 2>/dev/null || true; }
set_str() { pb "Delete :$1"; /usr/libexec/PlistBuddy -c "Add :$1 string $2" "$PL"; }

set_str CFBundleDisplayName "Dr. Muskel Coach"
set_str NSHealthShareUsageDescription "Dr. Muskel Coach liest deine Schritte aus Apple Health, um sie in deinem Tagesfortschritt anzuzeigen."
set_str NSHealthUpdateUsageDescription "Dr. Muskel Coach kann abgeschlossene Trainings in Apple Health speichern."
set_str NSCameraUsageDescription "Die Kamera wird für den Essens-Scan und Fortschrittsfotos genutzt."
set_str NSPhotoLibraryUsageDescription "Für Fortschrittsfotos und dein Profilbild kannst du Bilder aus deiner Mediathek wählen."
set_str NSMicrophoneUsageDescription "Das Mikrofon wird nur für die Spracheingabe beim Coach genutzt."
pb "Delete :ITSAppUsesNonExemptEncryption"
/usr/libexec/PlistBuddy -c "Add :ITSAppUsesNonExemptEncryption bool false" "$PL"

# HealthKit-Berechtigung (wird beim signierten Build wirksam)
cat > "$APP/App.entitlements" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.developer.healthkit</key><true/>
  <key>com.apple.developer.healthkit.access</key><array/>
</dict></plist>
EOF
PBX=ios/App/App.xcodeproj/project.pbxproj
if ! grep -q CODE_SIGN_ENTITLEMENTS "$PBX"; then
  sed -i '' 's/PRODUCT_BUNDLE_IDENTIFIER = /CODE_SIGN_ENTITLEMENTS = App\/App.entitlements;\
				PRODUCT_BUNDLE_IDENTIFIER = /' "$PBX"
fi
grep -c CODE_SIGN_ENTITLEMENTS "$PBX"
echo "iOS-Projekt eingerichtet"
