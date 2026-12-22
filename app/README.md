# NoStandby App (Flutter)

Steuer- und Einrichtungs-App für die NoStandby-Steckdosenleiste.
Läuft auf **Android** und (zum Testen) auf **Linux-Desktop**.

## Starten und testen

```bash
cd nostandby/app
flutter pub get
flutter run -d linux          # Desktop-Test ohne Handy
flutter test                  # Unit-Tests (Modelle)
flutter analyze               # statische Analyse
```

APK für das Handy bauen:

```bash
flutter build apk --release
# Ergebnis: build/app/outputs/flutter-apk/app-release.apk
```

Die APK auf das Handy kopieren (Dateimanager, USB) oder
`adb install build/app/outputs/flutter-apk/app-release.apk` ausführen.

## Geräteadresse

Oben rechts über das Netzwerk-Symbol einstellbar, gespeichert in
`shared_preferences`:

- Setup-Modus (eigener AP): `http://192.168.4.1` (Standard)
- Heimnetz: die IP, die der ESP im Router bekommen hat

## Reiter

| Reiter | Inhalt |
|---|---|
| **Steckdosen** | Live-Status aller drei Steckdosen (mA, W, Zustand, Restzeit), Schalter, Fehlerhinweis bei fehlender Verbindung |
| **WLAN** | Setup-Anleitung, Netzsuche, **QR-Code vom Router scannen** (nur Android), SSID/Passwort, Speichern & Neustart, Netzwerk entfernen |
| **Einstellungen** | Standby-/Betriebsschwelle, Abschaltzeit, Kalibrierung mit Referenzlast, aktuelle Messwerte |

## APK aufs Handy bringen

```bash
flutter build apk --release
# Ergebnis: build/app/outputs/flutter-apk/app-release.apk  (~50 MB)

# bequem nach Windows kopieren:
cp build/app/outputs/flutter-apk/app-release.apk \
   /mnt/c/Users/<windows-benutzer>/Downloads/nostandby-app.apk
```

Auf dem Handy die Datei antippen → „Unbekannte Quellen zulassen" bestätigen.

## Erster Test: WLAN einrichten

1. Der ESP startet ohne gespeicherte Zugangsdaten als Access Point:
   **`NoStandby-Setup`**, Passwort **`nostandby`**, IP `192.168.4.1`.
2. Am Handy dieses WLAN wählen (Android meldet „kein Internet" – trotzdem
   verbunden bleiben).
3. App öffnen → Reiter **WLAN** → **Suchen** → Heimnetz antippen →
   Passwort eingeben → **Speichern & Neustart**.
   Statt tippen geht auch **QR-Code vom Router scannen** (nur Android, siehe unten).
4. Der ESP startet neu und verbindet sich mit dem Heimnetz. Dabei verschwindet
   das WLAN `NoStandby-Setup` – das Handy springt **normalerweise von allein**
   zurück ins Heimnetz (sonst von Hand umschalten).
5. Die App sucht danach **bis zu 4× im Abstand von 5 s** per UDP-Broadcast und
   setzt die Geräteadresse automatisch („Verbunden! … unter http://…").
   Wird nichts gefunden: oben rechts über das Netzwerk-Symbol die IP eintragen
   oder **Gerät suchen** tippen.
6. Reiter **Steckdosen** zeigt Zustand, Strom und Restzeit.

## WLAN-QR-Code vom Router scannen (nur Android)

Im Reiter **WLAN** gibt es unter dem SSID-Feld den Knopf
**QR-Code vom Router scannen**. Er öffnet die Kamera; der Code steht meist auf
der Rückseite des Routers oder in der Router-App des Anbieters.

- Gelesen wird das Standardformat `WIFI:S:<SSID>;T:<WPA|WEP|nopass>;P:<Passwort>;;`
  (Parser: `lib/wifi_qr.dart`, Tests: `test/wifi_qr_test.dart`).
- SSID und Passwort werden **nur in die Felder eingetragen** – gespeichert wird
  erst mit **Speichern & Neustart**.
- Fremde QR-Codes (Links, Produktcodes) werden ignoriert, der Scanner läuft weiter.
- Der Knopf erscheint **nur auf Android**; das Paket `mobile_scanner`
  unterstützt Linux/Windows nicht. Auf dem Linux-Desktop wird wie bisher
  von Hand eingetragen.
- Die APK wird dadurch ca. 3–10 MB größer (MLKit ist mit eingepackt, funktioniert
  also ohne Play-Dienste-Download).

## Netzwerk entfernen (Gerät in den Setup-Modus zurückversetzen)

Im Reiter **WLAN** → Karte „3. Speichern" → Button **Netzwerk entfernen**
(Sicherheitsabfrage). Er löscht auf der Steckdose SSID, Passwort **und den
API-Token** (`POST /api/reset`, ab Firmware 0.1.3); beim Neustart erzeugt die
Firmware automatisch einen **neuen Token**. Das Gerät startet in den Setup-Modus
(WLAN `NoStandby-Setup`, `http://192.168.4.1`).

Danach setzt die App die Geräteadresse **automatisch** auf `http://192.168.4.1`
zurück, leert SSID-/Passwortfeld und zeigt im Reiter WLAN einen Hinweis: Handy
mit `NoStandby-Setup` verbinden → QR-Code scannen (oder SSID/Passwort eintippen)
→ **Speichern & Neustart**. Den neuen Token holt die App dabei automatisch per
Pairing. Ohne App geht es auch mit **Taster 4, 12 s**.

Hinweis: Solange das Handy im Setup-WLAN hängt, bietet Android „Im Netzwerk
anmelden" an (Captive Portal). Tippst du darauf, öffnet der Browser die
Statusseite der Steckdose – seit Firmware 0.1.4 holt sie sich den Token dort
selbst, es kommt **keine Token-Abfrage** mehr.

## Was die App kann

| Reiter | Funktion |
|---|---|
| Steckdosen | Ein/Aus-Schalter, mA, W, Zustand, Grund, Restzeit bis Abschaltung, Warnung bei Messbereichsende |
| WLAN | Netze suchen, QR-Code vom Router scannen (nur Android), SSID/Passwort speichern (Neustart), Netzwerk entfernen (SSID/Passwort löschen, Gerät zurück in den Setup-Modus) |
| Einstellungen | Standby-/Betriebsschwelle, Abschaltzeit, Kalibrierung, aktuelle Messwerte |

## Wichtig beim Testen

- **Ein/Aus funktioniert unabhängig von der Strommessung** – die Schalter
  wirken direkt auf die Relais.
- **Ohne Last schaltet die Automatik ab:** Taste 5 s halten → Relais an →
  nach 10 s Messfenster → kein Strom erkannt → nach 120 s wieder aus.
  Das ist die gewünschte No-Standby-Funktion, kein Fehler.
- **Stromwerte sind kalibrierbar:** Standard 31,97 counts/A (Annahme
  ACS712-20A). Mit einer Referenzlast lässt sich der Wert unter
  **Einstellungen → Kalibrierung** feinjustieren; ohne Kalibrierung sind
  mA/W Schätzwerte.


1. Am Handy das WLAN **`NoStandby-Setup`** wählen (Passwort `nostandby`).
2. App öffnen → Reiter **WLAN** → **Suchen** → Netz antippen.
3. Passwort eingeben → **Speichern & Neustart** (der ESP startet neu).
4. Handy zurück ins Heimnetz, in der App oben rechts die neue Geräte-IP setzen.

> Android-Hinweis: Ab Android 10 darf eine App das WLAN nicht mehr selbst
> umschalten. Das Verbinden mit `NoStandby-Setup` erfolgt deshalb über die
> Android-WLAN-Einstellungen – die App prüft danach nur, ob das Gerät unter
> `192.168.4.1` antwortet.

## Android-Manifest (wichtig, sonst geht gar nichts)

Im Release-Build müssen zwei Dinge im **`android/app/src/main/AndroidManifest.xml`**
stehen – `flutter create` legt sie **nicht** an (INTERNET nur im Debug-Manifest):

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>

<application
    android:label="NoStandby"
    android:usesCleartextTraffic="true">   <!-- ESP spricht HTTP, kein HTTPS -->
```

Fehlerbilder, die das verursacht:

| Meldung in der App | Ursache |
|---|---|
| `SocketException … Operation not permitted, errno = 1` | INTERNET-Berechtigung fehlt |
| `CLEARTEXT communication … not permitted` | `usesCleartextTraffic` fehlt |
| `TimeoutException after 0:00:06` | Netzwerk ok, aber Geräte-IP nicht erreichbar (falsches WLAN / falsche IP) |

## Aufbau

| Datei | Aufgabe |
|---|---|
| `lib/main.dart` | App, Reiter-Navigation, Geräteadresse |
| `lib/models.dart` | Datenmodelle (`DeviceStatus`, `SocketStatus`, `WifiNetwork`) |
| `lib/api_client.dart` | HTTP-Client für `/api/*` |
| `lib/screens/dashboard_screen.dart` | Steckdosen mit Polling (2 s) |
| `lib/screens/setup_screen.dart` | WLAN-Einrichtung |
| `lib/screens/settings_screen.dart` | Schwellen, Timer, Kalibrierung |
| `test/models_test.dart` | Unit-Tests der JSON-Auswertung |
