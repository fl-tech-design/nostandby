# NoStandby App (Flutter)

Steuer- und Einrichtungs-App für die NoStandby-Steckdosenleiste.
Läuft auf **Android** (Produktiv), auf **Linux-Desktop** (zum Testen) und ist
für **iOS** vorbereitet (Anleitung unten → „iOS (iPhone/iPad)").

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

## Geräteliste

Die App verwaltet **mehrere Steckdosen**. Die Liste liegt in
`shared_preferences` (JSON, Schlüssel `nostandby_devices` + `nostandby_active`);
die alten Einzelwerte `nostandby_host`/`nostandby_token` werden beim ersten
Start automatisch übernommen.

- Startseite **Steckdosen** = Kartenliste (Name, Adresse, aktives Gerät).
  Antippen öffnet die Steuerung mit Live-Werten. Eine frische Installation
  startet **leer** („Steckdose suchen"); Platzhalter mit der Setup-Adresse
  `192.168.4.1` und ohne Token werden beim Start entfernt.
- **＋ Steckdose**: im Netz suchen (UDP-Discovery), QR-Code scannen oder von
  Hand eintragen. Beim Suchen werden auch geänderte DHCP-Adressen über den
  Token wieder zugeordnet.
- **QR-Code zeigen** (Gerätemenü, Detailseite, Einstellungen) teilt eine
  Steckdose mit einem zweiten Handy. Der Token steht dabei im Klartext im Bild –
  nicht weitergeben. Taster 4 (12 s) erzeugt ein neues Token, danach sind alte
  QR-Codes ungültig.
- Setup-Modus (eigener AP): Adresse `http://192.168.4.1` (Standard);
  Heimnetz: die IP, die der Router dem ESP gegeben hat.

## Reiter

| Reiter | Inhalt |
|---|---|
| **Steckdosen** | Geräteliste (Name, Adresse, aktives Gerät); Antippen öffnet Live-Status der drei Steckdosen (mA, W, Zustand, Restzeit) mit Schaltern, Geräte-Menü und QR-Teilen |
| **WLAN** | Setup-Anleitung, Netzsuche, **QR-Code vom Router scannen** (nur Android), SSID/Passwort, Speichern & Neustart, Netzwerk entfernen |
| **Einstellungen** | Standby-/Betriebsschwelle **für alle Steckdosen**, Abschaltzeit, Kalibrierung mit Referenzlast, aktuelle Messwerte, API-Token + QR-Code zeigen · Schwellen **je Steckdose** im Reiter „Steckdosen" (Zeile „Standby … / Betrieb …" antippen, App 0.4.2) |

## APK aufs Handy bringen

```bash
flutter build apk --release
# Ergebnis: build/app/outputs/flutter-apk/app-release.apk  (~50 MB)

# bequem nach Windows kopieren:
cp build/app/outputs/flutter-apk/app-release.apk \
   /mnt/c/Users/<windows-benutzer>/Downloads/nostandby-app.apk
```

Auf dem Handy die Datei antippen → „Unbekannte Quellen zulassen" bestätigen.

## iOS (iPhone/iPad) – Bauen auf dem Mac

Das iOS-Projekt liegt fertig im Repo (`ios/`, vorbereitet am 23.12.2026,
Ticket #7). Bauen geht **nur auf macOS**: unter Linux/Windows kennt die
Flutter-CLI gar kein `flutter build ios` (dort gibt es nur `apk`, `appbundle`,
`linux`, `web`, …).

### Voraussetzungen auf dem Mac

| Was | Anforderung |
|---|---|
| Xcode | **15.0 oder neuer** – Flutter 3.47.9 verlangt mindestens Xcode 15; einmal öffnen und Zusatzwerkzeuge/Lizenz bestätigen |
| Flutter | **3.47.9 stable** (gleiche Version wie CI und Entwicklungsumgebung) |
| CocoaPods | **nicht nötig** – Flutter 3.47 nutzt Swift Package Manager (standardmäßig aktiv), und alle verwendeten Plugins (`mobile_scanner`, `shared_preferences`, `package_info_plus`) bringen ein `Package.swift` mit. Deshalb gibt es auch kein `Podfile` im Repo. |
| Apple-ID | nur für Installation/Start auf einem echten Gerät (Signierung) |

### Klonen und bauen

```bash
git clone https://github.com/fl-tech-design/nostandby.git
cd nostandby/app
flutter pub get                                    # legt ios/Flutter/Generated.xcconfig + SPM-Paket an
flutter build ios --release --no-codesign
```

- `--no-codesign` baut ohne Apple-Konto, die App bleibt unsigniert – gut, um zu
  prüfen, ob alles übersetzt. Flutter gibt am Ende den Pfad aus
  (Standard: `build/ios/iphoneos/Runner.app`).
- Version und Build-Nummer kommen aus `pubspec.yaml` (`0.4.1+10`); ein Bump dort
  gilt automatisch für Android **und** iOS.
- Simulator statt Gerät: `flutter build ios --simulator` bzw.
  `flutter run -d <simulator-id>` (Kamera gibt es dort nicht).

### Auf einem echten iPhone/iPad starten

1. iPhone per Kabel anschließen und in Xcode einmal als vertrauenswürdig
   bestätigen.
2. `open ios/Runner.xcworkspace` → Ziel **Runner** → **Signing & Capabilities** →
   Team (Apple-ID) wählen. Bundle-ID steht im Repo: **`de.fltech.nostandby`**
   (bei Konflikt z. B. `de.fltech.nostandby.dev`).
3. `flutter devices` – das iPhone muss auftauchen → `flutter run --release -d <device-id>`.
4. Beim ersten Start fragt iOS **„Lokales Netzwerk erlauben?"** – erlauben,
   sonst findet die App die Steckdose nicht.

### Was für iOS schon eingetragen ist (`ios/Runner/Info.plist`)

| Eintrag | Wozu |
|---|---|
| `NSLocalNetworkUsageDescription` | iOS-14-Abfrage „Lokales Netzwerk" (Heimnetz-Suche + HTTP) |
| `NSAppTransportSecurity → NSAllowsLocalNetworking` | HTTP statt HTTPS (Pendant zu `usesCleartextTraffic` bei Android) |
| `NSBonjourServices` (`_nostandby._tcp`, `_http._tcp`) | Bonjour/mDNS – die Firmware meldet sich als `nostandby.local` |
| `NSCameraUsageDescription` | QR-Scanner (`mobile_scanner`) |

Anzeigename **NoStandby**, Bundle-ID **`de.fltech.nostandby`**, Mindestversion
**iOS 15.0**, Swift Package Manager statt CocoaPods.

### Grenzen auf iOS (Stand 23.12.2026)

- **Gerätesuche per UDP-Broadcast** funktioniert auf iOS erst mit dem
  Apple-Entitlement `com.apple.developer.networking.multicast` (Antrag nötig,
  Wartezeit Wochen). Bis dahin die Steckdose über **＋ → Von Hand eintragen**
  (Adresse + API-Token) hinzufügen.
- **QR-Scanner-Knöpfe** gibt es nur auf Android (`Platform.isAndroid` in
  `setup_screen.dart` / `devices_screen.dart`); auf iOS SSID und Passwort von
  Hand eintragen.
- **App-Icon** ist auf iOS noch das Flutter-Standardlogo (Android nutzt
  `assets/icon/app_icon.png`).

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
| Einstellungen | Standby-/Betriebsschwelle (alle Steckdosen), Abschaltzeit, Kalibrierung, aktuelle Messwerte · je Steckdose im Reiter Steckdosen (App 0.4.2) |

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
| `lib/main.dart` | App, Reiter-Navigation, Discovery + Adress-Heilung |
| `lib/device.dart` | Gerätemodell (`NoStandbyDevice`) |
| `lib/device_store.dart` | Geräteliste in shared_preferences + Migration |
| `lib/device_finder.dart` | Discovery-Abgleich (Adresse über Token korrigieren) |
| `lib/device_qr.dart` | QR-Format `nostandby://device?v=1&…` |
| `lib/models.dart` | Datenmodelle (`DeviceStatus`, `SocketStatus`, `WifiNetwork`) |
| `lib/api_client.dart` | HTTP-Client für `/api/*` |
| `lib/screens/devices_screen.dart` | Startseite: Geräteliste |
| `lib/screens/device_detail_screen.dart` | Steuerung + Geräte-Menü |
| `lib/screens/device_qr_screen.dart` | QR-Code zeigen (`qr_flutter`) |
| `lib/screens/dashboard_screen.dart` | Steckdosen mit Polling (2 s) |
| `lib/screens/setup_screen.dart` | WLAN-Einrichtung |
| `lib/screens/settings_screen.dart` | Schwellen (alle Steckdosen), Timer, Kalibrierung, Token/QR |
| `test/models_test.dart` | Unit-Tests der JSON-Auswertung |
| `test/device_test.dart` | Unit-Tests des Gerätemodells |
| `test/device_store_test.dart` | Unit-Tests: Migration, Speichern, Duplikate |
| `test/device_qr_test.dart` | Unit-Tests des QR-Formats |
| `test/device_finder_test.dart` | Unit-Tests der Adress-Heilung |
| `test/wifi_qr_test.dart` | Unit-Tests des WLAN-QR-Parsers |
