# NFC Zeiterfassung (Flutter)

Minimalistische NFC-Zeiterfassungs-App fuer Android mit CSV-Speicherung.

## Kernfunktionen

- NFC-Tag scannen und automatisch Ein-/Ausstempeln (Toggle-Logik)
- Manuelle Stempelung ueber Mitarbeiterauswahl als Fallback
- Bestaetigungsanzeige: `X eingestempelt/ausgestempelt um` und `HH:mm Uhr` (zwei Zeilen)
- Automatische Rueckkehr zum Scan-Screen nach 5 Sekunden
- Persistenz via Repository-Pattern (aktuell CSV, spaeter DB/API austauschbar)
- Admin-Bereich (CSV-Export, LAN-API) nach Freischaltung per Admin-NFC oder auf dem Emulator

## CSV-Dateien

Die Dateien liegen im **internen App-Speicher** (keine Berechtigung „Alle Dateien verwalten“).

- `employees.csv`: `id;name;nfcTagId`
- `stamps.csv`: `employeeId;timestamp;type`

## Admin-Modus

- Auf Emulatoren ist der Admin-Modus automatisch aktiv; auf Geraeten wird er per **Admin-NFC** freigeschaltet (beim ersten Mal: Admin-Tag einrichten).
- Die CSV-Pfade sind fest im App-Datenverzeichnis; im Admin-Dialog werden sie angezeigt, Export erfolgt per **Speichern unter** (Zielordner frei waehlbar).
- Optional: **LAN-API** im Admin-Dialog; Verbindung zum Zentralserver per QR (`t`,`c`,`n`,`u` aus der Server-Admin-UI). Die App meldet ihre LAN-Adresse an den Server und speichert das zurückgegebene Bearer-Secret als **Argon2id (PHC-String)**, mit Rate-Limit bei fehlgeschlagenen Versuchen.

## Entwicklung

1. Flutter SDK installieren
2. Dependencies holen:
   - `flutter pub get`
3. Tests ausfuehren:
   - `flutter test`
   - `flutter test integration_test`
4. App starten:
   - `flutter run`

## Release

Release-APKs werden mit einem gemeinsamen **Dev-Keystore** (ECDSA P-256) signiert, damit Updates per APK-Installation funktionieren. Ohne `key.properties` faellt der lokale Release-Build auf den Debug-Key zurueck; CI verlangt die GitHub-Secrets.

### Einmaliges Keystore-Setup

Keystore erzeugen (Passwoerter sicher notieren, Dateien nicht committen):

```bash
keytool -genkey -v \
  -keystore android/upload-keystore.jks \
  -alias upload \
  -keyalg EC -groupname secp256r1 -validity 10000
```

`android/key.properties` fuer lokale Builds (nicht committen):

```properties
storePassword=<passwort>
keyPassword=<passwort>
keyAlias=upload
storeFile=upload-keystore.jks
```

### GitHub Secrets (Actions)

Unter *Settings → Secrets and variables → Actions* anlegen:

| Secret | Inhalt |
|--------|--------|
| `ANDROID_KEYSTORE_BASE64` | `base64 -w0 android/upload-keystore.jks` (Linux) |
| `ANDROID_KEYSTORE_PASSWORD` | Store-Passwort |
| `ANDROID_KEY_ALIAS` | z. B. `upload` |
| `ANDROID_KEY_PASSWORD` | Key-Passwort |

### APK ueber GitHub Actions

- **Manueller Build:** Im Repo unter *Actions* den Workflow *Build APK* starten (*Run workflow*). Das fertige APK liegt als **Artifact** `app-release-apk` im Lauf.
- **GitHub Release:** `version` in [`pubspec.yaml`](pubspec.yaml) anheben und committen. Tag mit Praefix `v` setzen und pushen, z. B. `git tag v0.2.0 && git push origin v0.2.0`. Der Workflow *Release APK* baut das APK und legt ein Release mit Datei `nfc-time-tracking-<Tag>.apk` an.

**Migration:** Bereits installierte APKs (Debug-signiert) einmal deinstallieren, bevor die neue signierte Version installiert wird.

### Lokal

- Android APK: `flutter build apk --release` (mit `android/key.properties` und Keystore wie oben)
- Android App Bundle: `flutter build appbundle --release`
