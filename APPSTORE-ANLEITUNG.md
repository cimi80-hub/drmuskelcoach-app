# Dr. Muskel Coach in den App Store bringen – Anleitung (nur iPhone)

Alles Technische ist vorbereitet. Du musst nur noch die Schritte machen, die Apple an dein Konto bindet.
Reihenfolge einhalten. Alles geht im Safari am iPhone (bei Apple-Seiten ggf. „Desktop-Website anfordern“).

## 1. Freischaltung abwarten
Du bekommst eine Mail „Welcome to the Apple Developer Program“. Vorher geht nichts.

## 2. App-ID anlegen (5 Min.)
1. developer.apple.com › Account › **Certificates, Identifiers & Profiles** › **Identifiers** › **+**
2. **App IDs** › **App** › Weiter
3. Description: `Dr Muskel Coach` · Bundle ID **Explicit**: `com.drmuskelcoach.app`
4. Bei Capabilities **HealthKit** anhaken › Continue › Register

## 3. App in App Store Connect anlegen (5 Min.)
1. appstoreconnect.apple.com › **Apps** › **+** › **Neue App**
2. Plattform **iOS** · Name **Dr. Muskel Coach** · Primäre Sprache **Deutsch**
3. Bundle-ID **com.drmuskelcoach.app** · SKU: `drmuskelcoach` · Zugriff: Vollständig

## 4. API-Schlüssel für GitHub (5 Min.)
1. App Store Connect › **Benutzer und Zugriff** › **Integrationen** › **App Store Connect API** › **Team-Schlüssel** › **+**
2. Name `GitHub`, Zugriff **Admin** (nötig, damit GitHub die Zertifikate selbst anlegen darf) › Generieren
3. Notiere **Issuer-ID** (oben) und **Schlüssel-ID**.
4. **API-Schlüssel laden** – geht nur einmal! Die Datei `AuthKey_XXXX.p8` landet in „Dateien“ › Downloads.
5. In der Dateien-App die Datei lange drücken › **Umbenennen** › Endung `.p8` in `.txt` ändern. Antippen, gesamten Text markieren (inkl. `-----BEGIN PRIVATE KEY-----` und `-----END PRIVATE KEY-----`) und kopieren.

**Team-ID:** developer.apple.com › Account › **Mitgliedschaft** › Team-ID (10 Zeichen).

## 5. Secrets bei GitHub eintragen
github.com/cimi80-hub/drmuskelcoach-app › **Settings** › **Secrets and variables** › **Actions** › **New repository secret**:

| Name | Wert |
|---|---|
| `APPLE_TEAM_ID` | Team-ID |
| `ASC_KEY_ID` | Schlüssel-ID |
| `ASC_ISSUER_ID` | Issuer-ID |
| `ASC_KEY_P8` | kompletter Text der .p8-Datei |

Danach die .txt-Datei in „Dateien“ löschen.

## 6. App hochladen (automatisch, ca. 20 Min.)
GitHub-App oder Safari › Repo **drmuskelcoach-app** › **Actions** › **TestFlight hochladen** › **Run workflow**.
Grüner Haken = fertig. Nach 10–30 Min. ist der Build in App Store Connect › **TestFlight** sichtbar.
Installiere die App über die **TestFlight**-App auf deinem iPhone und teste: Anmelden, Apple Health, Erinnerung, Konto löschen (mit einem Testkonto!).

## 7. Texte und Screenshots hochladen (automatisch)
Actions › **App-Store-Einträge hochladen** › **Run workflow**.
Lädt Beschreibung, Untertitel, Stichwörter, Links, Prüfhinweis und Screenshots (DE + EN) aus dem Ordner `appstore/`.

## 8. Demo-Konto für Apple anlegen
Apple braucht ein Konto zum Testen, weil die App eine Registrierung verlangt.
1. Lege bei netcup ein Postfach an, z. B. `appreview@cimi3.de`.
2. Registriere dich damit in der App und bestätige die Mail.

## 9. Restliche Angaben in App Store Connect (einmalig, ca. 20 Min.)
**App-Informationen**
- Kategorie: **Gesundheit und Fitness**
- Inhaltsrechte: „Enthält Inhalte Dritter?“ – **Ja**, „Ich habe die nötigen Rechte“ (z. B. Lebensmitteldaten, KI-Antworten von Google Gemini)
- Altersfreigabe: Fragebogen ausfüllen. Gesundheits-/medizinische Infos: **selten/gering** (Tipps bei Zerrungen usw.), alles andere **Nein/Keine**.

**Preise und Verfügbarkeit:** Preis **0 € (kostenlos)**, alle Länder oder nur DE/AT/CH.

**App-Datenschutz** (Datenschutzrichtlinie: `https://drmuskelcoach.com/datenschutz.html`) – „Erfassen Sie Daten?“ **Ja**:
(Stand 24.12.2026, dieselbe Liste steht in `scripts/PrivacyInfo.xcprivacy`; Tracking überall **Nein**)

| Datentyp | Verwendet für | Verknüpft |
|---|---|---|
| Name | App-Funktionalität, Analyse | Ja |
| E-Mail-Adresse | App-Funktionalität | Ja |
| Benutzer-ID | App-Funktionalität, Analyse | Ja |
| Geräte-ID | App-Funktionalität, Analyse | Ja |
| Kaufverlauf | App-Funktionalität, Analyse | Ja |
| Fitness | App-Funktionalität | Ja |
| Gesundheit | App-Funktionalität | Nein |
| Fotos oder Videos | App-Funktionalität | Nein |
| Sonstige Benutzerinhalte | App-Funktionalität | Ja |
| Ungefährer Standort | Analyse | Nein |
| Produktinteraktion | Analyse | Nein |
| Andere Datentypen (Altersgruppe) | Analyse | Nein |

**EU-Händlerstatus (DSA):** **Kein Händler** wählen – die App ist kostenlos ohne Käufe. Dann zeigt Apple keine Adresse/Telefonnummer an.

**Version 1.0 (App Store-Seite)**
- Build auswählen (aus Schritt 6)
- **Informationen für die App-Prüfung:** Anmeldung erforderlich ✓, Benutzername/Passwort des Demo-Kontos aus Schritt 8, deine Kontaktdaten (sieht nur Apple). Der englische Hinweistext ist schon eingetragen.
- Veröffentlichung: **Manuell** (dann bestimmst du den Tag)

Dann **Zur Prüfung hinzufügen** › **Zur Prüfung einreichen**. Die Prüfung dauert meist 1–3 Tage.

## Was schon vorbereitet ist
- iPhone-App lädt drmuskelcoach.com, Webseite bleibt unverändert
- In der iPhone-App **kein Verkauf**, kein Stripe, keine „Als App installieren“-Hinweise (Apple-Regel 3.1.1)
- **Konto löschen** im Profil (Apple-Regel 5.1.1(v)), auch auf der Webseite
- Native Funktionen gegen Ablehnung „nur eine Webseite“ (Regel 4.2): Apple-Health-Schritte, Trainings-Mitteilungen
- Datenschutz-Manifest, Export-Angabe (keine Verschlüsselung), nur iPhone (keine iPad-Screenshots nötig)
- App-Icon aus deinem Logo, Screenshots DE/EN (1290 × 2796)

## Falls Apple ablehnt
Die Ablehnung kommt mit Begründung im „Resolution Center“. Schick sie an Claude – meist reicht eine kleine Änderung an der Webseite, ohne neuen Build.


## Version 1.1 – Verkauf über Apple (In-App-Kauf)

Voraussetzung: „Vertrag für gebührenpflichtige Apps“ ist **Aktiv** (Geschäftliches › Verträge).

**1. Zwei In-App-Käufe anlegen** (App › Monetarisierung › In-App-Käufe bzw. Abonnements):

| Referenzname | Produkt-ID | Typ | Preis |
|---|---|---|---|
| 7-Tage-Testversion | `com.drmuskelcoach.app.trial7` | Nicht-Verbrauchsartikel (Non-Consumable) | **0 €** (Gratis) |
| Vollversion 12 Monate | `com.drmuskelcoach.app.full12` | Abonnement **ohne automatische Verlängerung** (Non-Renewing) | 19,99 € |

Die Produkt-IDs müssen **genau so** geschrieben sein. Je Produkt: Anzeigename + Beschreibung auf Deutsch und Englisch, ein Prüfungs-Screenshot (Kaufseite der App) und Hinweis für die Prüfung.

- 7-Tage-Testversion – DE: „7 Tage alle Funktionen kostenlos testen. Endet automatisch, keine Kosten.“ – EN: „Try every feature free for 7 days. Ends automatically, no cost.“
- Vollversion 12 Monate – DE: „Alle Funktionen für 12 Monate. Keine automatische Verlängerung.“ – EN: „All features for 12 months. Does not renew automatically.“

**2. Erstattungen automatisch übernehmen:** App-Informationen › **App Store-Servermitteilungen** › Produktions- und Sandbox-URL:
`https://muskel-coach-server.cimi80.workers.dev/apple/notify` (Version 2)

**3. Version 1.1 anlegen**, Build 1.1.0 auswählen, beide In-App-Käufe der Version hinzufügen, Prüfungshinweise aus `appstore/metadata/review_information/notes.txt` übernehmen.

**4. Zum Verkaufsstart:** im Entwicklermodus der App den Verkaufsmodus einschalten, DSA-Status auf „Händler“ umstellen, Anschrift ins Impressum.

## Version 1.2 – Abos (Monat 4,99 € mit 7 Tagen gratis, Jahr 19,99 €)

Erst einreichen, wenn Version 1.1 freigegeben ist. 1.1 bleibt im App Store, bis 1.2 freigegeben ist.
Die Kaufseite zeigt die Abos automatisch, sobald Apple sie ausliefert – vorher bleibt alles wie in 1.1.

| Produkt-ID | Art | Dauer | Preis | Einführungsangebot |
|---|---|---|---|---|
| com.drmuskelcoach.app.sub.month | Abo mit automatischer Verlängerung | 1 Monat | 4,99 € | kostenlos, 1 Woche |
| com.drmuskelcoach.app.sub.year | Abo mit automatischer Verlängerung | 1 Jahr | 19,99 € | keins |

Beide Abos in **einer** Abonnementgruppe „Vollversion“ (Rang 1 = Jahr, Rang 2 = Monat).
Die alten Produkte trial7 und full12 bleiben bestehen (Wiederherstellen für bisherige Käufer), werden aber nicht mehr angeboten.

App Store Connect, Schritt für Schritt:
1. App → Monetarisierung → **Abos** → Abonnementgruppe **„+“** → Referenzname `Vollversion`.
   Gruppen-Lokalisierung: Deutsch „Dr. Muskel Coach Vollversion“, Englisch „Dr. Muskel Coach Full Version“.
2. In der Gruppe **„+“** → Referenzname `Monats-Abo`, Produkt-ID `com.drmuskelcoach.app.sub.month`.
   - Abodauer: 1 Monat · Verfügbarkeit: alle Länder · Preis: Basisland Deutschland 4,99 €
   - Lokalisierung DE: Name „Vollversion Monat“, Beschreibung „Alle Funktionen, monatlich kündbar“
   - Lokalisierung EN: Name „Full Version Monthly“, Beschreibung „All features, cancel monthly“
   - Prüfinformationen: Screenshot der Kaufseite + Notiz „Monthly plan, 7-day free trial, then €4.99/month.“
   - Einführungsangebote → „+“ → alle Länder, Beginn sofort, kein Ende, **Kostenlos**, Dauer **1 Woche**
3. In der Gruppe **„+“** → Referenzname `Jahres-Abo`, Produkt-ID `com.drmuskelcoach.app.sub.year`.
   - Abodauer: 1 Jahr · Preis 19,99 € · Lokalisierung „Vollversion Jahr“ / „Full Version Yearly“, „Alle Funktionen, jährlich kündbar“ / „All features, cancel yearly“
   - Prüfinformationen wie oben, Notiz „Yearly plan, €19.99/year.“ · kein Einführungsangebot
4. Ränge in der Gruppe: Jahr oben (Rang 1), Monat darunter (Rang 2).
5. Server-Benachrichtigungen sind schon eingerichtet (`/apple/notify`, Version 2) – Verlängerungen und Erstattungen kommen dort an.
6. Nach Freigabe von 1.1: „+ Version“ → 1.2.0 → Build 1.2.0 wählen → Beschreibung und Neuerungen aus `appstore/metadata` → Anmerkungen aus `appstore/metadata/review_information/notes.txt`.
   Die 7 neuen Screenshots (DE + EN, mit Überschrift und Handy-Rahmen) liegen in `appstore/screenshots` – hochladen per Actions › **App-Store-Einträge hochladen**, sobald Version 1.2.0 angelegt ist.
7. Vorher in der App das Prüfkonto auf Lite zurücksetzen (Kundenverwaltung → appreview → „Auf Lite zurücksetzen“).
8. Bei beiden Abos „Zur Prüfung hinzufügen“ → bestehenden Entwurf wählen → bei Version 1.2.0 ebenso → „Zur Prüfung übermitteln“.

Testen in TestFlight: Im Testsystem dauert ein Monat 5 Minuten und ein Jahr 1 Stunde; Abos verlängern sich dort bis zu 12-mal.
