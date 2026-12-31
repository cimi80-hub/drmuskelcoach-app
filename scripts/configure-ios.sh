#!/usr/bin/env bash
# Richtet das (bei jedem Build neu erzeugte) iOS-Projekt ein:
# Texte für Berechtigungen, HealthKit-Berechtigung, App-Name.
set -euo pipefail
APP=ios/App/App
PL="$APP/Info.plist"
pb() { /usr/libexec/PlistBuddy -c "$1" "$PL" 2>/dev/null || true; }
set_str() { pb "Delete :$1"; /usr/libexec/PlistBuddy -c "Add :$1 string $2" "$PL"; }

set_str CFBundleDisplayName "Dr. Muskel Coach"
# Weitere Namen, unter denen Siri die App versteht (höchstens drei) – Gesprochenes schreibt Siri oft zusammen
plutil -replace INAlternativeAppNames -json '[{"INAlternativeAppName":"Muskel Coach"},{"INAlternativeAppName":"Muskelcoach"},{"INAlternativeAppName":"Dr. Muskelcoach"}]' "$PL"
set_str NSHealthShareUsageDescription "Dr. Muskel Coach liest Schritte, aktive Kalorien, Puls und Trainings für deinen Tagesfortschritt sowie Gewicht, Körperfett und Magermasse deiner Waage für dein Profil und dein Kalorienziel."
set_str NSHealthUpdateUsageDescription "Dr. Muskel Coach speichert deine abgeschlossenen Trainings, Läufe und Radtouren in Apple Health – so zählen sie auch für deine Aktivitätsringe auf der Apple Watch."
set_str NSBluetoothAlwaysUsageDescription "Bluetooth wird nur genutzt, um das Gewicht direkt von deiner Körperwaage zu lesen, wenn du das einschaltest."
set_str NSCameraUsageDescription "Die Kamera wird für den Essens-Scan und Fortschrittsfotos genutzt."
set_str NSPhotoLibraryUsageDescription "Für Fortschrittsfotos und dein Profilbild kannst du Bilder aus deiner Mediathek wählen."
set_str NSMicrophoneUsageDescription "Das Mikrofon wird nur für die Spracheingabe beim Coach genutzt."
set_str NSSpeechRecognitionUsageDescription "Deine Frage an den Coach und deine Mahlzeiten von der Apple Watch werden per Spracherkennung in Text umgewandelt."
set_str NSLocationWhenInUseUsageDescription "Beim Laufen, Gehen oder Radfahren zeichnet Dr. Muskel Coach deine Strecke per GPS auf. Die Strecke bleibt auf deinem iPhone."
set_str NSLocationAlwaysAndWhenInUseUsageDescription "Damit deine Strecke auch bei gesperrtem Bildschirm weiter aufgezeichnet wird, solange du eine Aufzeichnung gestartet hast. Die Strecke bleibt auf deinem iPhone."
# Hintergrund-Standort: nur während einer gestarteten Lauf-Aufzeichnung (blaue Anzeige in der Statusleiste)
pb "Delete :UIBackgroundModes"
/usr/libexec/PlistBuddy -c "Add :UIBackgroundModes array" -c "Add :UIBackgroundModes:0 string location" "$PL"
pb "Delete :ITSAppUsesNonExemptEncryption"
/usr/libexec/PlistBuddy -c "Add :ITSAppUsesNonExemptEncryption bool false" "$PL"

# „Neuerungen“ in die App legen – das Neuigkeiten-Fenster zeigt sie bei neuen Versionen automatisch
plutil -replace MCReleaseNotesDE -string "$(cat appstore/metadata/de-DE/release_notes.txt)" "$PL"
plutil -replace MCReleaseNotesEN -string "$(cat appstore/metadata/en-US/release_notes.txt)" "$PL"

# Eigene Links (drmuskelcoach://widget/<Ziel>): vom Widget geht es auch ohne, für Safari und App-Store-Aktionen muss iOS sie kennen
plutil -replace CFBundleURLTypes -json '[{"CFBundleURLName":"com.drmuskelcoach.app","CFBundleURLSchemes":["drmuskelcoach"]}]' "$PL"

# Gemeinsamer Speicher mit dem Widget (SharedStore.swift); die Team-Kennung setzt Xcode beim Bauen ein
set_str MCSharedGroup '$(AppIdentifierPrefix)com.drmuskelcoach.app.shared'

# HealthKit-Berechtigung (wird beim signierten Build wirksam)
cat > "$APP/App.entitlements" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.developer.healthkit</key><true/>
  <key>com.apple.developer.healthkit.access</key><array/>
  <key>com.apple.developer.associated-domains</key><array><string>webcredentials:drmuskelcoach.com</string></array>
  <key>keychain-access-groups</key><array><string>$(AppIdentifierPrefix)com.drmuskelcoach.app</string><string>$(AppIdentifierPrefix)com.drmuskelcoach.app.shared</string></array>
</dict></plist>
EOF
PBX=ios/App/App.xcodeproj/project.pbxproj
if ! grep -q CODE_SIGN_ENTITLEMENTS "$PBX"; then
  sed -i '' 's/PRODUCT_BUNDLE_IDENTIFIER = /CODE_SIGN_ENTITLEMENTS = App\/App.entitlements;\
				PRODUCT_BUNDLE_IDENTIFIER = /' "$PBX"
fi
grep -c CODE_SIGN_ENTITLEMENTS "$PBX"

# Nur iPhone (kein iPad) – sonst verlangt Apple zusätzlich iPad-Screenshots
sed -i '' 's/TARGETED_DEVICE_FAMILY = "1,2";/TARGETED_DEVICE_FAMILY = 1;/g' "$PBX"
grep -q 'TARGETED_DEVICE_FAMILY = 1;' "$PBX" || echo "Hinweis: TARGETED_DEVICE_FAMILY nicht gefunden"
pb "Delete :UISupportedInterfaceOrientations~ipad"

# Sprachen der App (für App-Store-Anzeige)
pb "Delete :CFBundleLocalizations"
/usr/libexec/PlistBuddy -c "Add :CFBundleLocalizations array" "$PL"
for d in scripts/lproj/*.lproj; do /usr/libexec/PlistBuddy -c "Add :CFBundleLocalizations: string $(basename "$d" .lproj)" "$PL"; done

# Datenschutz-Manifest (Apple-Pflicht seit 2024)
cp scripts/PrivacyInfo.xcprivacy "$APP/PrivacyInfo.xcprivacy"
gem list -i xcodeproj >/dev/null 2>&1 || gem install xcodeproj --no-document >/dev/null || gem install --user-install xcodeproj --no-document >/dev/null
ruby scripts/add-privacy.rb
ruby scripts/add-lproj.rb
ruby scripts/add-siri.rb
python3 scripts/patch-speech.py
python3 scripts/patch-health.py
ruby scripts/add-watch.rb
ruby scripts/add-widget.rb
echo "iOS-Projekt eingerichtet"
