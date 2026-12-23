# Project Brain – NoStandby

> **Einstiegspunkt für neue Chats.** Der Agent hält diese Datei bei jeder
> Änderung aktuell (Versionen, Stand, Probleme, Issues). Wer hier neu
> einsteigt: erst diese Datei lesen, dann loslegen – der Rest des Repos muss
> nur bei Bedarf nachgeschaut werden. Stand: 2026-12-23.

## Versionen (getrennt!)

| Komponente | Version | Ort |
|---|---|---|
| **Firmware** (Steckdose) | **0.1.5** | `firmware/src/config.h` → `FW_VERSION`, sichtbar in `/api/info` + `/api/status` |
| **App** (Handy) | **0.4.2** | `app/pubspec.yaml` (`0.4.2+11`), sichtbar in Einstellungen → Versionen |

Regel: **Jede Änderung an einer Komponente = eigener Versions-Bump**, nie dieselbe
Nummer für App und Firmware.

## Was ist das?

Selbstgebaute Steckdosenleiste auf **Wemos D1 Mini (ESP8266)** mit drei
Schaltsteckdosen, drei Stromsensoren (ACS712 über CD74HC4051) und vier
Tastern. Kernfunktion: Gerät per 5-s-Tastendruck einschalten; läuft nur
Standby, schaltet die Leiste nach 120 s das Relais ab („NoStandby").
Steuerung über eine Flutter-App im Heimnetz (kein Fernzugriff).

## Hardware (am Gerät verifiziert)

| Funktion | GPIO | D1 Mini | Hinweis |
|---|---|---|---|
| Mux S0/S1/S2 | 5 / 4 / 0 | D1 / D2 / D3 | CD74HC4051, E (INH) auf GND |
| Mux OUT | A0 | A0 | |
| Relais 1/2/3 | 12 / 13 / 15 | D6 / D7 / D8 | **active LOW**; D8 ist Boot-Pin (Relais 3 kann beim Boot kurz anziehen) |
| LED | 16 | D0 | invertiert |
| ESP | – | – | MAC `8c:aa:b5:78:22:5f`, 4 MB Flash, IP 192.168.1.225, WLAN yallo_0625527 |

**Stromversorgung:** 5-V-Handyladegerät (auseinandergenommen und in die Leiste
eingebaut) speist den Wemos D1 Mini direkt über den **5V-Pin**.
**Es ist kein Stabilisierungs-Kondensator verbaut** (Stand 23.12.2026; wird
nachgerüstet). Folge: Beim Schalten bricht die 5 V messbar ein, alle drei
ACS712-Nullpunkte wandern gemeinsam um ~4 Counts (≈ 128 mA scheinbarer Strom) –
siehe Punkt 1 der bekannten Probleme (Issue #9).

**Mux-Kanäle** (per `muxscan` geprüft): 0–3 = Taster 4/3/1/2 · **4, 6, 7 = ACS712** · 5 = tot (alte Firmware las dort „Sensor 2" → immer 0).

**Taster:** 1–3 = Steckdose 1–3 im **1:1-Mapping** (5 s halten = ein/aus) ·
**4 = Pairing (5 s) / WLAN-Reset (12 s)** – der Reset löscht seit Firmware 0.1.3
**SSID, Passwort und API-Token** (neuer Token beim nächsten Boot). Zuordnung am
22.12.2026 festgelegt
(Issue #2): die alte Firmware schaltete anders (T2→Relais 1, T3→Relais 2,
T4→Relais 3, T1 ohne Funktion) – bewusst verworfen, weil T4 seit v0.1.0
Pairing/Reset ist. Die 5-s-Halten-Logik selbst ist noch nicht mit Last erprobt.

## Firmware (`firmware/`, PlatformIO, env `d1_mini`)

`main.cpp` (Zeitplanung, Taster-4-Logik) · `config.h` (Pins/Schwellen) ·
`mux` · `buttons` · `relays` (gestaffelt, active LOW) · `powermeter`
(RMS um Offset, Offset-Tracking) · `standby` (Zustandsautomat OFF→PROBE→ON→TIMER) ·
`settings` (LittleFS `/config.json`: WLAN, Token, Schwellen, Kalibrierung) ·
`wificonfig` (Setup-AP + Captive Portal / STA, mDNS `nostandby.local`) ·
`discovery` (UDP 4210, Broadcast `NOSTANDBY?` → JSON mit IP) ·
`api` + `webui.h` (JSON-API, Token, Pairing-Fenster).

**API:** `/api/info` (frei) · `/api/pair` (nur Setup-AP oder Pairing-Fenster) ·
alles andere braucht `X-Token`. Test-Sketches: `muxscan`, `adctest`, `relaytest`,
`buttontest`, `sensormap`.

**Zustände je Steckdose:** OFF → (Taste 5 s) PROBE (10 s Blindfenster) → ON →
(I < 25 mA) TIMER (120 s) → OFF (Reason `standby_timeout`). Hysterese: > 60 mA
zurück auf ON. **Seit Firmware 0.1.5 sind beide Schwellen je Steckdose
einstellbar** (`standbyMa[3]` / `onMa[3]` in `/config.json`; alte Dateien mit
einer einzelnen Zahl werden beim Laden auf alle drei Dosen übernommen).

## App (`app/`, Flutter, v0.4.2)

Alle Screens liegen unter `app/lib/screens/`, Widgets unter `app/lib/widgets/`.

`main.dart` (Navigation, Startseite = Geräteliste, Discovery + Adress-Heilung) ·
`device.dart` (Modell `NoStandbyDevice`: id, Name, Host, Token) ·
`device_store.dart` (JSON-Liste in shared_preferences, Migration der alten
Einzelwerte `nostandby_host`/`nostandby_token`) · `device_finder.dart`
(Discovery-Abgleich, korrigiert geänderte DHCP-Adressen über den Token) ·
`device_qr.dart` (QR-Format `nostandby://device?v=1&n=…&h=…&t=…`) ·
`models.dart` · `api_client.dart` (X-Token, TokenException) · `discovery.dart`
(UDP-Broadcast) · `wifi_qr.dart` (Parser für Router-QR `WIFI:S:…;T:…;P:…;;`) ·
`devices_screen.dart` (Startseite: Kartenliste, ＋ = Suche/QR/manuell) ·
`device_detail_screen.dart` (Steuerung + Geräte-Menü) ·
`dashboard_screen.dart` (Polling 2 s, Schalter, **Hysterese je Steckdose**
(Zeile antippen → Dialog), Gerät suchen / Adresse / Token) ·
`setup_screen.dart` (WLAN-Scan, **QR-Code scannen** (nur Android), Passwort mit
Auge-Symbol, speichern → Discovery) · `qr_scan_screen.dart` (Kamera-Scanner,
`mobile_scanner`, Modus WLAN **oder** Steckdose) · `device_qr_screen.dart`
(QR-Anzeige mit `qr_flutter`, Klartext-Warnung) · `settings_screen.dart`
(Schwellen für alle Steckdosen, Timer, Kalibrierung, **API-Token anzeigen +
QR zeigen**).

**App-Icon:** Quelle `app/assets/icon/app_icon.png` (mit **Qwen-Image** erstellt,
manuell überarbeitet) → daraus `android/app/src/main/res/mipmap-*/ic_launcher.png`
(48/72/96/144/192 px, ImageMagick). Bildnachweis in `README.md` →
„Bildnachweis" und `app/assets/icon/README.md`.

**Plattformordner:** `android/` (Produktiv), `linux/` (Desktop-Test) und `ios/`
seit 23.12.2026 **vorbereitet** (Ticket #7, per
`flutter create --platforms=ios` erzeugt). **Gebaut/getestet wird iOS nur auf
macOS** (Xcode + Swift Package Manager) – unter Linux entstehen nur die Dateien.
Bundle-ID `de.fltech.nostandby` (Tests `de.fltech.nostandby.RunnerTests`),
Anzeigename „NoStandby", Deployment-Target iOS 15.0. `ios/Runner/Info.plist`:
`NSLocalNetworkUsageDescription` (iOS-14-Abfrage fürs Heimnetz),
`NSBonjourServices` (`_nostandby._tcp`, `_http._tcp`),
`NSAppTransportSecurity → NSAllowsLocalNetworking` (HTTP statt HTTPS, Pendant zu
`usesCleartextTraffic`), `NSCameraUsageDescription` (QR-Scanner). `app/.metadata`
kennt die Plattform `ios`, `analysis_options.yaml` schließt `ios/**` aus (wie
`android/**`, `linux/**`). Kein Versions-Bump – nur Plattformdateien, kein
Dart-Code geändert.

**Bauanleitung iOS:** `app/README.md` → „iOS (iPhone/iPad)": Xcode **≥ 15**,
`flutter pub get`, `flutter build ios --release --no-codesign`; für ein echtes
Gerät Team in Xcode wählen (`open ios/Runner.xcworkspace`), beim ersten Start
„Lokales Netzwerk" erlauben. Kein `Podfile` nötig (Swift Package Manager, alle
Plugins liefern `Package.swift`), Version kommt aus `pubspec.yaml`. Ein
macOS-CI-Job ist bewusst **nicht** eingerichtet (nicht Priorität) – ein
iOS-Build wurde daher noch nie ausgeführt.

## Aktueller Stand

| Funktion | Status |
|---|---|
| Relais schalten (API/App/Web) | ✅ API getestet (curl mit Token) |
| WLAN-Provisioning (AP → Heimnetz) | ✅ funktioniert |
| Token-Schutz, Pairing-Fenster, WLAN-Reset (Taster 4) | ✅ seit Firmware 0.1.0 |
| Discovery (IP automatisch finden) | ✅ eingebaut |
| App holt Token automatisch | ✅ (Taster 4, 5 s halten → App pairt sich selbst) |
| App zeigt Steckdosen | ✅ Schalten + Live-Werte bestätigt |
| **Geräteliste (mehrere Steckdosen)** | ✅ App 0.4.0: Startseite als Liste (Name, Adresse, aktiv), ＋ = Discovery / QR / manuell, Migration der alten Einzelwerte, Duplikat-Prüfung, Auto-Adress-Heilung (Token-Abgleich). **App 0.4.1: frische Installation startet leer** (kein Phantom „Steckdose 1" mit 192.168.4.1); Platzhalter ohne Token wird beim Start entfernt. **Gerätetest bestanden** (erstes Handy: Migration/Live-Werte/QR; zweites Handy: per QR übernommen) |
| **QR-Teilen einer Steckdose** | ✅ App 0.4.0: QR unter „QR-Code zeigen" (Liste/Einstellungen/Detail), Format `nostandby://device?v=1&n=…&h=…&t=…`; Scanner erkennt WLAN- und Steckdosen-QR. Token steht im QR im Klartext; Taster 4/12 s macht alte QR ungültig |
| Verlaufsgraph (Sparkline 30 s je Steckdose) | ✅ App 0.2.1 |
| WLAN-QR-Code des Routers scannen (füllt SSID/Passwort) | ✅ App 0.3.0, nur Android (`mobile_scanner`) · **am Gerät getestet 22.12.2026** (Netzwerk entfernen → Setup-AP → QR-Scan → speichern → wieder im Heimnetz) |
| Netzwerk entfernen (SSID/Passwort/Token löschen) | ✅ App 0.3.1: Button mit Sicherheitsabfrage, App springt danach automatisch auf `http://192.168.4.1` + Hinweis · App 0.3.3: SSID-/Passwortfeld wird dabei geleert · **Firmware 0.1.3: löscht auch den API-Token, beim Boot wird ein neuer erzeugt** · alternativ Taster 4 12 s |
| Fehlerkarte im Reiter Steckdosen | ✅ App 0.3.3: unterscheidet Verbindungsfehler (Hinweis „Gerät im Setup-Modus? → Reiter WLAN") und Token-Fehler (Pairing-Hinweis + Token-Button) |
| Reiter Steckdosen im Setup-Modus | ✅ App 0.3.4: erkennt den Setup-Modus über `/api/info` (ohne Token) und zeigt nur eine ruhige Hinweis-Karte – keine Token-Meldung, kein Token-Button |
| Browser-Seite im Setup-Modus | ✅ Firmware 0.1.4: holt den Token automatisch per `/api/pair` (kein Prompt). Wichtig, weil Androids Captive-Portal („Im Netzwerk anmelden") diese Seite öffnet, sobald das Handy im Setup-WLAN hängt |
| Gerätesuche nach „Speichern & Neustart“ | ✅ App 0.3.2: bis zu 4 Versuche im Abstand von 5 s (vorher 1× nach 9 s) |
| Versionen getrennt (Firmware 0.1.5 / App 0.4.2) + Anzeige | ✅ |
| **Hysterese je Steckdose** | ✅ Firmware 0.1.5: `standbyMa[3]`/`onMa[3]` in `/config.json`, Migration alter Einzelwerte auf alle drei Dosen; `/api/status` liefert beide Werte je Steckdose (global zusätzlich = Steckdose 1, für App ≤ 0.4.1); `POST /api/config` akzeptiert Zahl (alle), Array (je Dose) oder `{"socket":2,…}` (eine Dose). Alle sechs Envs bauen fehlerfrei. **App 0.4.2:** `SocketStatus` liest `standby_ma`/`on_ma` je Steckdose (Fallback auf global für FW ≤ 0.1.4), `api_client.setSocketConfig()` setzt eine Dose; in der Steckdosen-Karte ersetzt die Zeile „Standby < … · Betrieb > …" (antippen → Dialog) die bisherige technische Zeile; **Sperre:** Einzelwerte werden nur bei Firmware ≥ 0.1.5 geschrieben (`supportsSocketThresholds`), sonst erscheint ein Hinweis – ältere Firmware ignoriert `socket` und würde alle drei Dosen ändern; `flutter analyze` sauber, 43 Tests grün (#11) · **Ausgeliefert 23.12.2026:** Firmware 0.1.5 per `pio run -t upload` geflasht (`/dev/ttyUSB0`, Hash verifiziert, `/api/info` → `fw 0.1.5`), Migration am Gerät bestätigt (55/80 mA auf allen drei Dosen), Einzelwert-Test `{"socket":1,"standby_ma":100,"on_ma":200}` → **nur** Dose 1 geändert, danach zurückgesetzt; APK 0.4.2 (versionCode 11) per `adb install -r` aufs Handy (moto g35 5G) |
| **CI bei Push** (Firmware + App) | ✅ seit 23.12.2026 aktiv: erster Lauf grün (7/7 Jobs in 3 min, [Run 51197201741](https://github.com/fl-tech-design/nostandby/actions/runs/51197201741)) |
| **Release mit firmware.bin + APK** | ✅ seit 23.12.2026: erster Release `fw0.1.4-app0.4.1` mit `nostandby-firmware-0.1.4.bin` + `nostandby-app-0.4.1-build10.apk` ([Release](https://github.com/fl-tech-design/nostandby/releases/tag/fw0.1.4-app0.4.1)) |
| Messwerte 0 bei Relais AUS | ✅ Firmware 0.1.2 |
| Standby-Automatik | ✅ 22.12.2026 mit echter Last getestet (Tablet-Ladegerät, Abschaltung bei 100 % Akku) · ⚠️ Impulsladungen des Ladegeräts treiben den Messwert kurz hoch → Timer startet neu; mit `timeout_s = 10` stabil |
| **Strommessung** | ⚠️ Verdrahtung in Ordnung, aber **Nullpunkt-Drift**: beim Schalten bricht die 5-V-Versorgung ein, alle drei Nullpunkte wandern gemeinsam (~4 Counts ≈ 128 mA scheinbarer Strom) → die Anzeige besteht überwiegend aus dem Offset-Fehler statt aus Laststrom (Befund 23.12.2026, **Issue #9 geschlossen**) · **Kondensator an der 5-V-Versorgung fehlt** (wird nachgerüstet) · Sensor-Definition abgeschlossen (#1 geschlossen, Sensortyp nicht weiter verfolgt) |
| Taster 4 (Pairing/Reset) | ✅ bestätigt = Mux-Kanal 0 |
| Taster 1–3 → Steckdose 1–3 | ✅ 1:1 festgelegt (Issue #2) · 5-s-Halten-Logik noch nicht mit Last erprobt |

## Bekannte Probleme / offene Punkte

1. **Nullpunkt-Drift / scheinbarer Strom (Issue #9, Befund 23.12.2026,
   geschlossen 23.12.2026)** – *kein Verdrahtungsfehler*:
   Die drei ACS712 sitzen korrekt in ihren eigenen Zweigen (je ein Sensor im
   stromführenden Leiter nach dem Relais, drei getrennte Abgänge von der
   Zuleitung) – am 23.12.2026 über `/api/status` (mit Token) geprüft.
   Beleg: Relais 2 (Steckdose **leer**) ein- und wieder ausschalten hob **alle
   drei** Messwerte um 100–150 mA (Dose 1: 110 → 220 mA, Dose 3: 200 → 350 mA);
   eine leere Steckdose kann keinen Strom liefern.
   Ursache: Beim Schalten bricht die **5-V-Versorgung** ein – `raw` aller drei
   Kanäle fällt gleichzeitig von 849 auf 845 (−4 Counts ≈ −12,5 mV). Die ACS712
   sind ratiometrisch und wandern gemeinsam. Die Firmware rechnet
   `RMS = sqrt(mean((sample − offset)²))`, bei reiner Gleichverschiebung ist das
   genau `|raw − offset|`: 7 Counts × 31,97 = 224 mA (angezeigt 211–226 mA),
   9 Counts → 288 mA (angezeigt 261–271 mA). **Die Anzeige besteht überwiegend
   aus dem Offset-Fehler, nicht aus Laststrom** (echte Lasten: 2–3 Counts).
   Verstärkend: `standby.cpp` führt den Nullpunkt **nur bei Relais AUS** nach
   (`trackOffset`) – bei eingeschaltetem Relais ist er eingefroren.
   Lösung: (a) **Kondensator an der 5-V-Versorgung nachrüsten** (Hardware,
   offen), (b) optional Firmware-Fix: Nullpunkt-Nachführung auch bei Relais EIN.
   Ein Austausch der Sensoren ist dafür **nicht** nötig.
2. **Sensor-Typ** (Issue #1, **geschlossen**): Annahme 20 A / 31,97 counts/A
   bleibt bestehen; die Typbestimmung wird nicht weiter verfolgt, weil die
   Stromsensoren voraussichtlich durch ein genaueres Modell ersetzt werden.
   Kalibrierung mit bekannter Last bleibt verfügbar (`POST /api/calibrate`,
   App → Einstellungen → Kalibrierung).
3. **Nullpunkt/Geisterstrom** (Issue #1, **geschlossen**): Seit Firmware 0.1.2
   wird der Offset bei jedem Boot aus dem gemessenen Rohwert übernommen
   (`main.cpp`, `calibrateOffsets`) und bei Relais AUS laufend nachgeführt
   (`standby.cpp` → `powermeter::trackOffset`); `/api/status` liefert bei AUS
   `ma = w = 0`, `raw`/`offset`/`cpa`/`sat` bleiben sichtbar. Kein
   Handlungsbedarf.
4. Reichweite: ADC sättigt bei ~5,4 A (20-A-Typ, kein Spannungsteiler).
5. Messbereich/Auflösung: 31 mA/Count; mit Mittelung ~3 mA. Für feine
   Standby-Erkennung wäre ADS1115 (16 Bit) nötig – liegt auf Eis.
6. **iOS vorbereitet und dokumentiert (Ticket #7)** – `ios/` liegt im Repo,
   Anleitung in `app/README.md` → „iOS (iPhone/iPad)". Ein Build braucht macOS
   (Xcode ≥ 15); **noch nie ausgeführt** (kein Mac, kein macOS-CI-Job – bewusst
   zurückgestellt). Offene Punkte:
   a. **UDP-Broadcast** der Discovery (`lib/discovery.dart` → 255.255.255.255:4210)
      erlaubt iOS nur mit dem Apple-Entitlement
      `com.apple.developer.networking.multicast` (Antrag, Wartezeit Wochen).
      Ohne Entitlement findet iOS die Steckdose nur per manueller Adresse oder
      QR-Code.
   b. **App-Icon:** `ios/Runner/Assets.xcassets/AppIcon.appiconset` enthält noch
      das Flutter-Standardicon, nicht `app/assets/icon/app_icon.png`.
   c. **QR-Scanner-Knöpfe** sind per `Platform.isAndroid` ausgeblendet
      (`setup_screen.dart`, `devices_screen.dart`) – auf iOS also nicht sichtbar,
      obwohl `mobile_scanner` iOS unterstützt (App-Code-Änderung nötig).
   d. **iOS-Job in CI/Release** fehlt (`ci.yml`, `release.yml` nur Ubuntu/Android) –
      erst sinnvoll, wenn der Build auf einem Mac grundsätzlich läuft.

## Build & Flashen

```bash
# USB durchreichen (Windows-Admin bzw. UAC):
nostandby/tools/attach-usb.cmd
# Firmware:
cd firmware && ~/.platformio/penv/bin/pio run -e d1_mini -t upload
# Log: python3 tools/boot_probe.py   (Reset + 74880/115200 Baud)
# App:
cd app && flutter analyze && flutter test && flutter build apk --release
# APK aufs Handy: adb connect <ip>:<port> && adb install -r build/.../app-release.apk
```

## CI / Release (GitHub Actions)

- **`.github/workflows/ci.yml`** – Prüfung bei jedem Push (alle Branches), bei
  Pull Requests und per Hand: Matrix über alle sechs Firmware-Envs
  (`d1_mini`, `muxscan`, `adctest`, `relaytest`, `buttontest`, `sensormap`) +
  `flutter analyze` + `flutter test`. Reine Prüfung, kein Upload, kein Flash.
  Versionen gepinnt wie lokal: PlatformIO **6.2.0**, Flutter **3.47.9** stable.
- **`.github/workflows/release.yml`** – Start per Tag `v*` **oder** manuell
  (Actions-Tab → „Run workflow", Tag dann `fw<FW>-app<App>`, z. B.
  `fw0.1.4-app0.4.1`; ohne führendes `v`, damit sich der Lauf nicht selbst
  auslöst). Baut `nostandby-firmware-<FW_VERSION>.bin` und
  `nostandby-app-<name>-build<build>.apk` und hängt beide an ein GitHub-Release
  (Titel + Notizen mit beiden Versionen). Die APK ist mit den **Debug-Keys**
  signiert – keine Secrets nötig, Installation per `adb install -r`.
- Repo bleibt **öffentlich**: öffentliche Repos verbrauchen kein
  Actions-Guthaben (private würde das Monatsguthaben belasten). Historie am
  23.12.2026 auf Klartext-Geheimnisse geprüft – sauber, 0 Forks, `legacy/`
  nie committet.
- **Erster Lauf** (23.12.2026, Commit `1412836`): grün – 7/7 Jobs in 3 min
  (sechs Firmware-Envs je ~40 s parallel, App 1 m 5 s).
- **Erstes Release** (23.12.2026, per Knopf gestartet): Tag `fw0.1.4-app0.4.1`,
  Assets `nostandby-firmware-0.1.4.bin` (395 KB) und
  `nostandby-app-0.4.1-build10.apk` (70 MB). Laufzeit: Firmware 29 s,
  APK 6 m 43 s, Release 20 s.
- Actions am 23.12.2026 auf die aktuellen Major-Versionen gehoben (alle laufen
  jetzt auf `node24`, die Warnung „Node.js 20 is deprecated" ist damit weg):
  `checkout@v7.0.1`, `cache@v6.1.0`, `setup-java@v6.3.0`,
  `upload-artifact@v7.0.2`, `download-artifact@v8.0.2`,
  `subosito/flutter-action@v2.24.0`. Release-Notes geprüft (Breaking Changes
  betreffen nur `pull_request_target`/`workflow_run` – hier nicht verwendet);
  die genutzten Inputs `if-no-files-found`, `retention-days` und
  `merge-multiple` in den neuen Versionen verifiziert.

## Sicherheit

- Kein Fernzugriff: nur LAN, kein Port-Forwarding, keine Cloud/Telemetrie.
- API-Token (`X-Token`, 32 Hex) in `/config.json`; Pairing nur im Setup-AP
  oder nach 5 s Taster 4 (physischer Zugriff).
- **Im Setup-Modus ist Pairing offen** (`/api/pair`) – der Token schützt dort
  nicht, sondern erst den Zugriff im Heimnetz. Deshalb holt sich auch die
  Browser-Seite der Steckdose den Token im Setup-Modus automatisch (FW 0.1.4).
- HTTP statt HTTPS (bewusst, lokales Netz). Setup-AP: `NoStandby-Setup` / `nostandby`.
- `legacy/` (alte .ino mit Klartext-Passwörtern) ist **nicht** im Repo.
- **Token nicht im Repo** (public): holen per Serial-Log (`[cfg] API-Token: …`)
  oder App → Einstellungen. Geräte-IP per UDP-Discovery (Port 4210) oder
  `nostandby.local`; im Heimnetz aktuell 192.168.1.225 (DHCP).

## Backlog (GitHub Issues #1–#11)

Offene Punkte liegen als Issues im Repo (https://github.com/fl-tech-design/nostandby/issues):
iOS (#7 – `ios/` + Bauanleitung in `app/README.md`, iOS-Build noch nie
ausgeführt; Rest siehe Punkt 6),
**Standby-Strom je Steckdose per Tastendruck anlernen (#10 – seit Firmware 0.1.5
sind die Schwellen je Steckdose einstellbar; das Anlernen per Taste fehlt noch)**.

Geschlossen: **Nullpunkt-Drift / scheinbarer Strom (#9, geschlossen
23.12.2026)** – kein Verdrahtungsfehler; 5-V-Einbruch beim Schalten (kein
Kondensator, ACS712 ratiometrisch) plus Nullpunkt-Nachführung nur bei Relais
AUS. Am Gerät verifiziert (Firmware 0.1.5 / App 0.4.2): `{"socket":1,…}`
änderte nur Steckdose 1, die anderen blieben unberührt. Offen bleibt nur die
Hardware: **Kondensator an der 5-V-Versorgung nachrüsten**.

Geschlossen: **Hysterese je Steckdose + technische Werte aus der
Steckdosen-Ansicht (#11, geschlossen 23.12.2026)** – Firmware 0.1.5
(`standbyMa[3]`/`onMa[3]` mit Migration alter Einzelwerte, `/api/status` und
`/api/config` abwärtskompatibel) und App 0.4.2 (`SocketStatus` mit Schwellen je
Steckdose, `setSocketConfig`, Versions-Sperre `supportsSocketThresholds`; Zeile
„Standby … · Betrieb …" in der Steckdosen-Karte statt Rohwert/Nullpunkt/
Kalibrierung, die bleiben in den Einstellungen). `flutter analyze` sauber,
43 Tests, alle sechs Firmware-Envs bauen.

Geschlossen: **README-Screenshots + Topics (#8, 23.12.2026)** –
`docs/screenshots/` mit vier App-Aufnahmen (IP-Adresse und API-Token
weichgezeichnet), Abschnitt „Screenshots“ + Bildnachweis-Zeile in `README.md`,
GitHub-Topics `esp8266, platformio, flutter, smart-home`. Kein Versions-Bump
(nur Doku/Repo-Settings, kein Firmware-/App-Code).

Geschlossen: **GitHub Actions (#5) und Release (#6)** – `ci.yml` (Matrix über
alle sechs Firmware-Envs + `flutter analyze`/`flutter test`, bei jedem Push)
und `release.yml` (Tag `v*` oder Knopf; `nostandby-firmware-<FW>.bin` +
`nostandby-app-<name>-build<build>.apk`). Erster CI-Lauf 7/7 grün, erstes
Release `fw0.1.4-app0.4.1` am 23.12.2026 erzeugt. Kein Versions-Bump nötig
(kein Firmware-/App-Code geändert).

Geschlossen: **Geräteliste (#4, geschlossen 23.12.2026)** – App 0.4.0/0.4.1:
`device.dart`/`device_store.dart` (JSON-Liste in shared_preferences, Migration
der Einzelwerte), `device_finder.dart` (Adress-Heilung über Token-Abgleich),
`devices_screen.dart` (Startseite als Liste, ＋ = Discovery/QR/manuell),
`device_detail_screen.dart` (Geräte-Menü) und `device_qr.dart` +
`device_qr_screen.dart` (QR-Teilen, `qr_flutter`). App 0.4.1 entfernt
Phantom-Einträge (192.168.4.1 ohne Token), frische Installation startet leer.
**Gerätetest:** erstes Handy (Migration, Live-Werte, QR-Anzeige), zweites Handy
(Steckdose per QR übernommen). 37 Unit-Tests.
Strommessung/Sensor-Typ (#1) – Sensor-Definition abgeschlossen
(Annahme 20 A bleibt), Sensoren werden voraussichtlich ersetzt.
Taster-Zuordnung (#2) – 1:1-Mapping entschieden (T1→Dose 1, T2→Dose 2,
T3→Dose 3, T4 = Pairing/Reset); die abweichende Zuordnung der alten Firmware
(T2→D1, T3→D2, T4→D3) wurde bewusst verworfen.
WLAN-QR-Code (#3, **geschlossen 22.12.2026**) – App 0.3.0: `wifi_qr.dart`
(Parser, 8 Unit-Tests) + `qr_scan_screen.dart` (Kamera, `mobile_scanner`),
Knopf im WLAN-Reiter nur auf Android; füllt SSID/Passwort, speichert nicht
automatisch. App 0.3.1–0.3.4: „Netzwerk entfernen“ (Sicherheitsabfrage, leert
die Felder, App springt auf `http://192.168.4.1`), Gerätesuche 4× alle 5 s,
im Setup-Modus keine Token-Meldung. Firmware 0.1.3: Reset löscht auch den
API-Token (neuer Token beim Boot). Firmware 0.1.4: Browser-Seite holt den Token
im Setup-Modus automatisch – Androids Captive-Portal („Im Netzwerk anmelden“)
öffnete diese Seite und verlangte vorher einen Token. **Gerätetest bestanden
22.12.2026.**

Kanban-Board: GitHub Projects (Scope `project` nötig: `gh auth refresh -s project`).
