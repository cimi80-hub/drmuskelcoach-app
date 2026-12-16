# Dr. Muskel Coach – iPhone-App

Native Hülle (Capacitor) um die Web-App von **https://drmuskelcoach.com**.
Die Webseite selbst liegt unverändert im Repo `drmuskelcoach`; Änderungen dort sind sofort auch in der App sichtbar.

Zusätzlich nur in der App:
- **Apple Health** – Schritte lesen (Plugin `@capgo/capacitor-health`)
- **Trainings-Erinnerungen** als lokale Mitteilungen (Plugin `@capacitor/local-notifications`)

App-Store-Veröffentlichung: siehe **APPSTORE-ANLEITUNG.md** (Workflows „TestFlight hochladen“ und „App-Store-Einträge hochladen“).

Gebaut wird in der Cloud über GitHub Actions (`.github/workflows/ios-build.yml`), kein Mac nötig.
Der Ordner `ios/` wird bei jedem Build neu erzeugt und von `scripts/configure-ios.sh` eingerichtet.
