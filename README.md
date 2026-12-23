# NoStandby – Steckdosenleiste mit Standby-Abschaltung

Selbstgebaute Steckdosenleiste auf **Wemos D1 Mini** (ESP8266): drei
Schaltsteckdosen, drei Stromsensoren (ACS712 über CD74HC4051-Multiplexer),
drei Relais und vier Taster.

**Kernfunktion:** Ein Gerät wird per 5-Sekunden-Tastendruck eingeschaltet.
Läuft es nur noch im Standby (Strom unter der Standby-Schwelle), startet ein
Timer – nach Ablauf (Standard **120 s**) trennt das Relais die Steckdose vom
Netz. Kommt das Gerät vorher wieder in Betrieb (Strom über der
Betriebs-Schwelle), läuft die Steckdose normal weiter (Hysterese).

## Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-geraeteliste.png" width="220" alt="Startseite mit Geräteliste"><br>
      <sub><b>Startseite</b> – Geräteliste, ＋ für Suche, QR oder manuelle Eingabe</sub></td>
    <td align="center"><img src="docs/screenshots/02-steuerung.png" width="220" alt="Steuerung mit Messwerten"><br>
      <sub><b>Steuerung</b> – Schalter je Steckdose, Strom/Leistung und Verlauf</sub></td>
    <td align="center"><img src="docs/screenshots/03-einstellungen.png" width="220" alt="Einstellungen"><br>
      <sub><b>Einstellungen</b> – Schwellen, Kalibrierung, Versionen, Token</sub></td>
    <td align="center"><img src="docs/screenshots/04-wlan.png" width="220" alt="WLAN-Einrichtung"><br>
      <sub><b>WLAN</b> – Heimnetz einrichten, QR-Code vom Router scannen</sub></td>
  </tr>
</table>

IP-Adressen und API-Token sind in den Bildern unkenntlich gemacht.

## Aufbau

```
nostandby/
├── firmware/          ESP8266-Firmware (PlatformIO, board = d1_mini)
│   └── README.md      Verdrahtung, Pin-Tabelle, Bring-up, API
├── app/               Flutter-App (Android, Linux-Desktop, iOS vorbereitet)
│   └── README.md      Bauen (APK + iOS), Testen, WLAN-Einrichtung
├── docs/screenshots/  App-Screenshots für diese README
└── legacy/            alte Kivy/Tkinter-App + alte .ino (nur Archiv)
```

## Schnellstart

```bash
# Firmware bauen und flashen (Gerät muss in WSL durchgereicht sein)
cd firmware
~/.platformio/penv/bin/pio run -t upload
~/.platformio/penv/bin/pio device monitor

# App starten (Desktop-Test ohne Handy)
cd app
flutter run -d linux

# App als APK bauen
flutter build apk --release

# iOS bauen – nur auf macOS (Xcode 15+), Anleitung: app/README.md → "iOS"
flutter build ios --release --no-codesign
```

## WLAN-Einrichtung (Provisioning)

1. Ohne gespeicherte Zugangsdaten startet der ESP als Access Point
   **`NoStandby-Setup`** (Passwort `nostandby`, IP `192.168.4.1`).
2. Handy mit diesem WLAN verbinden, App öffnen → Reiter **WLAN**.
3. Netz suchen, SSID + Passwort eintragen, **Speichern & Neustart**.
4. Der ESP verbindet sich mit dem Heimnetz; Handy zurück ins Heimnetz wechseln
   und in der App oben rechts die Geräteadresse anpassen.

Es gibt keine hart kodierten Zugangsdaten mehr in der Firmware (die alten
Passwörter aus der Kivy-Version sind damit hinfällig).

## Bedienung

| Aktion | Auslöser |
|---|---|
| Steckdose einschalten | Taster 5 s halten (oder App-Schalter) |
| Steckdose ausschalten | Taster 5 s halten (oder App-Schalter) |
| Automatische Abschaltung | Standby länger als `timeout_s` (Standard 120 s) |
| Alle Steckdosen aus | App: alle Schalter aus (gestaffelt, 150 ms Versatz) |
| Browser-Test | `http://<geräte-ip>/` (Statusseite mit Schaltern) |

## Zustände je Steckdose

```
OFF ──(Taste 5 s)──► PROBE (10 s Blindfenster für Einschaltstrom)
                        └──► ON ──(I < 25 mA)──► TIMER (120 s)
                               ▲                    │
                               └──(I > 60 mA)───────┤
                                                    └──► OFF (standby_timeout)
```

## Sicherheit

> ⚠️ Die Leiste arbeitet mit **230 V**. Arbeiten daran nur spannungsfrei,
> Relais mit ausreichendem Abstand zu Niederspannungsteilen, Sicherung
> vorsehen. Der ESP muss **dauerhaft** versorgt sein (Netzteil vor dem
> Relais), sonst kann die Steckdose nach der Abschaltung nicht per Taste
> wieder eingeschaltet werden.

## Bekannte Hardware-Grenzen

- **Sensor-Typ:** Annahme **ACS712-20A** (100 mV/A ≈ 31,97 counts/A). Die
  Typbestimmung wird nicht weiter verfolgt – die Stromsensoren werden
  voraussichtlich durch ein genaueres Modell ersetzt. Kalibrierung mit
  bekannter Referenzlast ist in der App möglich
  (Einstellungen → Kalibrierung).
- **Messbereich endet bei ca. 5,4 A** (Offset ≈ 852 Counts, ADC-Maximum 1023 →
  (1023 − 852) / 31,97 ≈ 5,35 A, gilt für die 20-A-Annahme). Darüber zeigt die
  App „Messbereich überschritten“ statt einer Wattzahl. Für die
  Standby-Erkennung ist das unkritisch.
- **Auflösung** durch Oversampling (48 Samples/Kanal, RMS) etwa 5–10 mA.
  Standby unter ~5 W ist grenzwertig erkennbar; ab ~10–15 W zuverlässig.
  Wenn feinere Messung nötig wird: ADS1115 nachrüsten (siehe `firmware/README.md`).
- **GPIO15 (D8, Relais 3)** ist ein Boot-Strapping-Pin mit Pull-Down: Relais 3
  kann beim Einschalten kurz anziehen. Nicht per Software vermeidbar.

## Bildnachweis

- **App-Icon** (`app/assets/icon/app_icon.png`, Quelle für die Android-Größen
  in `app/android/app/src/main/res/mipmap-*`): erstellt mit **Qwen-Image**
  (KI-Bildgenerator), anschließend manuell überarbeitet.
  Details: `app/assets/icon/README.md`.
- **App-Screenshots** (`docs/screenshots/`, aufgenommen am 23.12.2026 mit der
  Android-App; IP-Adressen und API-Token unkenntlich gemacht): echte Aufnahmen
  der App, keine Fremdmaterialien.
- Alles andere (Code, Doku, Schaltplan-Beschreibungen) stammt aus diesem Projekt
  und steht unter der MIT-Lizenz (siehe `LICENSE`).
