# Zentralserver: Stempel über mehrere Terminals (LAN)

Die Flutter-App stellt die LAN-API bereit. Für mehrere Scan-Geräte sammelt der **Zentralserver** Stempel per `GET` und verteilt fehlende Ereignisse per **`POST /v1/stamps`** auf die anderen Geräte.

## API auf dem Mobilgerät

- **Lesen:** `GET /v1/stamps` (Bearer), wie bisher.
- **Schreiben (Sync vom Server):** `POST /v1/stamps` mit JSON-Body:
  - Entweder ein **Array** von Stempelobjekten, oder ein Objekt `{"stamps": [ ... ] }`.
  - Jedes Element:
    - `employeeId` (string, Pflicht)
    - `timestamp` (ISO-8601, UTC-Instant, Pflicht)
    - optional `timeZoneIana` (string)
    - optional `utcOffsetMinutes` (ganze Zahl, gleiche Grenzen wie in der App)
  - Antwort: `{"inserted": <int>, "skipped": <int>}` — `skipped` zählt bereits vorhandene Dedupe-Treffer (inkl. doppelter Anfragen).

**Dedupe-Schlüssel:** gleicher `employeeId` und gleicher UTC-Instant (Mikrosekunden-Auflösung). Wiederholtes Senden derselben Stempelzeile ist idempotent.

## Geräteregister (Pairing)

1. Im Zentralserver-Admin: API-Client erzeugen → QR mit `t` (Pairing-Token), `c` (client_id), `n` (Label), `u` (Server-Basis-URL). Die Admin-UI muss über eine vom Tablet erreichbare LAN-IP geöffnet sein (nicht `localhost`).
2. Auf dem NFC-Tablet: Admin → LAN-API → **Zentralserver per QR verbinden** → QR scannen.
3. Die App meldet ihre LAN-IP und den Listen-Port per `POST /api/v1/device/pair/register` an den Zentralserver (`Authorization: Bearer <t>`).
4. Der Server schreibt `android_lan_targets` (Host/Port) und antwortet mit dem permanenten `secret`.
5. Die App speichert das Secret als Argon2id-Hash; der Zentralserver nutzt es für `GET`/`POST /v1/stamps` auf dem Tablet.

Das permanente Secret steht **nicht** im QR (nur das einmalige Pairing-Token).

## Ablauf auf dem Zentralserver

1. **Geräteregister:** erfolgt automatisch über QR-Pairing (siehe oben); je Terminal Basis-URL (z. B. `http://<ip>:8787`) und Bearer aus der Register-Antwort.
2. **Pull:** für jedes Gerät `GET /v1/stamps` mit Authorization. Antworten zu einer gemeinsamen Liste zusammenführen.
3. **Merge:** alle Einträge nach `timestamp` (UTC) sortieren. Duplikate mit gleichem Dedupe-Schlüssel entfernen (bei Konflikt eine Quelle bevorzugen oder erste behalten).
4. **Push:** für jedes Zielgerät die Menge _Ereignisse, die nach Pull+Merge existieren, aber auf diesem Gerät noch fehlen_ berechnen (Vergleich der Dedupe-Schlüssel mit der letzten `GET`-Antwort dieses Geräts). Dann `POST /v1/stamps` mit genau dieser Liste (oder Teillisten bei Größenlimits).
5. **Frequenz:** periodisch (z. B. alle 30–60 s) oder nach eigenem Trigger; nach lokalem Stempel auf A kann B erst nach dem nächsten Push-Zyklus den Stand haben — Zykluszeit bestimmt die maximale Verzögerung für korrektes Ein/Aus an einem anderen Terminal.

## Hinweise

- Die App leitet **Ein/Aus** aus der chronologischen Folge pro lokalem Kalendertag ab; alle Geräte müssen dieselbe **Rohereignisliste** sehen, damit das Verhalten konsistent bleibt.
- Optional kann der Server dieselbe Ableitung wie die App nutzen (Konzept „derive like app“); für die Synchronisation der Rohdaten reicht die obige Push-Logik.
- Netzwerk: Server und alle Tablets müssen sich im LAN gegenseitig per TCP erreichen können (Firewall, feste oder DHCP-Reservierung der Geräte-IPs).
