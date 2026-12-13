# Dr. Muskel Coach – iPhone-App

Native Hülle (Capacitor) um die Web-App von **https://drmuskelcoach.com**.
Die Webseite selbst liegt unverändert im Repo `drmuskelcoach`; Änderungen dort sind sofort auch in der App sichtbar.

Zusätzlich nur in der App:
- **Apple Health** – Schritte lesen (Plugin `@capgo/capacitor-health`)
- später: Apple-Kauf für die Vollversion, Push-Erinnerungen

Gebaut wird in der Cloud über GitHub Actions (`.github/workflows/ios-build.yml`), kein Mac nötig.
Der Ordner `ios/` wird bei jedem Build neu erzeugt und von `scripts/configure-ios.sh` eingerichtet.
