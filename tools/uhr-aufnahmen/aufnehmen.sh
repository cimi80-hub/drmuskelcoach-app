#!/bin/bash
# Nimmt die echten Ansichten der Watch-App im Apple-Watch-Simulator auf (macOS mit Xcode).
# Aufruf: aufnehmen.sh <Zielordner> [alles|pruefen-klein|pruefen-ultra]. Vorhandene Bilder bleiben; für neue Aufnahmen die alten vorher löschen.
# Die App-Quellen bleiben unverändert, gebaut wird aus einer Kopie.
set -euo pipefail
OUT=$1; HIER=$(cd "$(dirname "$0")" && pwd); QUELLE=${UHR_QUELLE:-"$HIER/../../scripts/watch/DrMuskelWatch"}   # UHR_QUELLE: Quellen eines anderen Branches
T=$(mktemp -d); APP="$T/Demo.app"; ID=com.drmuskelcoach.uhraufnahmen
mkdir -p "$OUT" "$APP"; cp "$QUELLE"/*.swift "$HIER/Demo.swift" "$T/"
# Für Beispieldaten öffnen: Startpunkt, Trainingsstand, Zeit, Unterseite der Ernährung
perl -0pi -e 's/\@main\n//; s/private func apply\(_ o/func apply(_ o/; s/\@Published private\(set\) var local:/\@Published var local:/; s/builder\?\.elapsedTime\(at: date\) \?\? 0 \}/demoSeconds }/' "$T/DrMuskelWatchApp.swift"
perl -0pi -e 's/\@State private var path: \[FoodRoute\] = \[\]/\@State private var path: [FoodRoute] = demoPath/' "$T/FoodView.swift"
perl -0pi -e 's/(\.padding\(\.top, -8\)[^\n]*\n            \})/$1.defaultScrollAnchor(demoScene == "unten" ? .bottom : .top)/' "$T/DrMuskelWatchApp.swift"   # Szene „unten“: Knöpfe am Ende der Ansicht
grep -q 'demoSeconds }' "$T/DrMuskelWatchApp.swift"; grep -q '= demoPath' "$T/FoodView.swift"
SDK=$(xcrun --sdk watchsimulator --show-sdk-path)
xcrun --sdk watchsimulator swiftc -swift-version 5 -O -parse-as-library -target "$(uname -m)-apple-watchos10.0-simulator" -sdk "$SDK" "$T"/*.swift -o "$APP/Demo"
cp "$QUELLE/foods.json" "$HIER/plan.json" "$APP/"
cat > "$APP/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$ID</string><key>CFBundleExecutable</key><string>Demo</string>
<key>CFBundleName</key><string>Muskel Coach</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.5</string><key>CFBundleVersion</key><string>1</string>
<key>CFBundleLocalizations</key><array><string>de</string><string>en</string></array>
<key>MinimumOSVersion</key><string>10.0</string><key>UIDeviceFamily</key><array><integer>4</integer></array>
<key>CFBundleSupportedPlatforms</key><array><string>WatchSimulator</string></array>
<key>WKApplication</key><true/><key>WKWatchOnly</key><true/>
<key>NSMicrophoneUsageDescription</key><string>Demo</string><key>NSHealthShareUsageDescription</key><string>Demo</string><key>NSHealthUpdateUsageDescription</key><string>Demo</string>
</dict></plist>
P
codesign -s - -f "$APP"
xcrun simctl list runtimes; xcrun simctl list devicetypes | grep -i ultra
RT=$(xcrun simctl list runtimes | grep -i watchos | tail -1 | sed 's/.* - //')
[ -n "$RT" ] || { echo "Keine watchOS-Laufzeit"; exit 1; }
geraet() { # erstes verfügbares Modell starten
  DEV=""
  for N in "$@"; do DEV=$(xcrun simctl create Uhr "$N" "$RT" 2>/dev/null) && break || DEV=""; done
  [ -n "$DEV" ] || { echo "Keines dieser Modelle verfügbar: $*"; return 1; }
  echo "Gerät: $N, $RT"
  xcrun simctl bootstatus "$DEV" -b
  xcrun simctl install "$DEV" "$APP"
}
bild() { # Name Szene Sprache Wert
  [ ! -f "$OUT/$3_$1.png" ] || return 0
  sudo date "$(date +%m%d)1009.10" >/dev/null || true
  xcrun simctl terminate "$DEV" "$ID" 2>/dev/null || true
  SIMCTL_CHILD_SZENE=$2 SIMCTL_CHILD_SPRACHE=$3 SIMCTL_CHILD_WERT=$4 xcrun simctl launch "$DEV" "$ID" -AppleLanguages "($3)" -AppleLocale "$([ "$3" = de ] && echo de_DE || echo en_US)" >/dev/null
  sleep "${5:-4}"
  xcrun simctl io "$DEV" screenshot --type=png "$OUT/$3_$1.png" >/dev/null 2>&1
}
case "${2:-alles}" in
pruefen-*) # Passt das Wichtigste ohne Scrollen? Nur zum Prüfen, nicht für den App Store.
  if [ "$2" = pruefen-klein ]; then geraet "Apple Watch SE 3 (40mm)" "Apple Watch SE (40mm) (2nd generation)" "Apple Watch Series 11 (42mm)"
  else geraet "Apple Watch Ultra 3 (49mm)" "Apple Watch Ultra 2 (49mm)"; fi
  OUT="$OUT/$2"; mkdir -p "$OUT"; echo "$N" > "$OUT/modell.txt"
  bild aufwaermen start de 0 15; rm -f "$OUT/de_aufwaermen.png"
  for L in de en; do bild satz satz $L 0; bild satz2 satz2 $L 0; bild pause pause $L 88; bild satz-lang satz-lang $L 0; bild zurueck zurueck $L 0; bild alles-fertig alles-fertig $L 0; bild unten unten $L 0; done
  ls "$OUT"; exit 0;;
esac
geraet "Apple Watch Ultra 3 (49mm)" "Apple Watch Ultra 2 (49mm)"
bild aufwaermen start de 0 15; rm -f "$OUT/de_aufwaermen.png"
for L in de en; do
  bild start start $L 0 6
  for K in 62.5 63 63.5 64 64.5 65; do bild "gewicht_$K" gewicht $L $K; done
  bild satz satz $L 0; bild satz2 satz2 $L 0; bild pause pause $L 88; bild liste liste $L 0; bild fertig fertig $L 0
  bild essen essen $L 0 6
  for G in 250 255 260 265 270 275 280 285 290 295 300; do bild "menge_$G" essen-menge $L $G 5; done
  bild gespeichert essen-gespeichert $L 300 6; bild heute essen-heute $L 0 6
done
ls "$OUT" | wc -l
