# NoStandby Firmware

ESP8266-Firmware für den Wemos D1 Mini. PlatformIO, Framework Arduino.

## Bauen und flashen

```bash
cd nostandby/firmware
~/.platformio/penv/bin/pio run                  # bauen
~/.platformio/penv/bin/pio run -t upload        # flashen
~/.platformio/penv/bin/pio device monitor       # serielle Ausgabe (115200)
```

Voraussetzung: Das Board muss in WSL sichtbar sein (`/dev/ttyUSB0`). Einmalig
in einer **Windows-PowerShell als Administrator**:

```powershell
usbipd bind   --busid 2-5     # BUSID aus "usbipd list" (CH340 = dein D1 Mini)
usbipd attach --wsl --busid 2-5
```

## USB durchreichen – was ist persistent?

| Befehl | Persistent? | Wann erneut nötig? |
|---|---|---|
| `usbipd bind --busid 2-5` | **Ja** (Windows-Registry) | nie wieder, bis `usbipd unbind --busid 2-5` |
| `usbipd attach --wsl --busid 2-5` | **Nein** | nach jedem Windows-Reboot, nach `wsl --shutdown`, nach dem Abziehen des Geräts |
| `usbipd attach --wsl --busid 2-5 --auto-attach` | Nein (aber komfortabler) | nach Windows-Reboot; **Replug** wird automatisch wieder verbunden |

Das erklärt auch die „Persisted“-Liste in `usbipd list`: Dort steht noch
`Serielles USB-Gerät (COM5)` – das ist der **alte Uno**, der ist gebunden.
Der CH340 (D1 Mini, BUSID 2-5) war nie gebunden und stand deshalb auf
`Not shared`.

### Komfort: Skript statt Tippen

```powershell
# Windows-PowerShell (fordert Adminrechte selbst an):
nostandby\tools\attach-usb.ps1
```

oder einfach **Doppelklick auf `nostandby\tools\attach-usb.cmd`**.
Das Skript sucht den CH340 (`1a86:7523`) selbst, ermittelt die BUSID und
führt `bind` + `attach --auto-attach` aus.

Aus WSL heraus geht es ebenfalls (UAC-Dialog erscheint auf dem Desktop):

```bash
powershell.exe -NoProfile -ExecutionPolicy Bypass -File \
  '\\wsl.localhost\Ubuntu\home\tohan\project_arduino\nostandby\tools\attach-usb.ps1'
```

### Vollständig automatisch nach dem Windows-Start

Aufgabenplanung → Aufgabe erstellen → Trigger „Bei Anmeldung“ → Aktion:

```
Programm:  powershell.exe
Argumente: -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden
           -File C:\Pfad\zu\attach-usb.ps1
```

Damit ist auch der `attach`-Schritt automatisiert (er läuft dann elevated,
weil die Aufgabe mit „Mit höchsten Privilegien ausführen“ angelegt wird).



## Original-Firmware sichern und wiederherstellen

Vor dem ersten Flashen wurde die Werksfirmware gesichert
(`~/arduino_backups/wemos_original_2026-12-21.bin`, 4 MB, MD5
`1b74a3f680daf8f7e4fb6aa710642212`, Gegenlesen verifiziert).

**Wichtig:** Ein einfaches `esptool read_flash` bricht über `usbipd` mit
`Corrupt data, expected 0x1000 bytes …` ab – auch bei 115200 Baud. Deshalb
gibt es ein blockweises Skript mit Wiederholung und Halbierung:

```bash
python3 nostandby/tools/dump_flash.py ~/arduino_backups/wemos_original.bin
# ~8 Minuten; jeder Block wird einzeln gelesen, bei Fehler wiederholt/halbiert
```

Wiederherstellen (überschreibt die aktuelle Firmware vollständig):

```bash
~/.platformio/penv/bin/python ~/.platformio/packages/tool-esptoolpy/esptool.py \
  --port /dev/ttyUSB0 --baud 115200 write_flash 0x0 \
  ~/arduino_backups/wemos_original_2026-12-21.bin
```

> Der Dump enthält die **alten WLAN-Zugangsdaten im Klartext** – nicht
> weitergeben und nicht ins Repository legen (liegt bewusst unter
> `~/arduino_backups`, außerhalb des Projekts).

## Verdrahtung (aus der alten Firmware übernommen)

| Funktion | GPIO | D1 Mini | Hinweis |
|---|---|---|---|
| Mux S0 | 5 | D1 | CD74HC4051 |
| Mux S1 | 4 | D2 | |
| Mux S2 | 0 | D3 | Boot-Pin (Pull-Up vorhanden) |
| Mux OUT | A0 | A0 | Ausgang des Multiplexers |
| Mux E / INH | – | GND | fest auf GND |
| Relais 1 | 12 | D6 | active LOW |
| Relais 2 | 13 | D7 | active LOW |
| Relais 3 | 15 | D8 | active LOW, **Boot-Pin mit Pull-Down** |
| LED | 16 | D0 | invertiert (LOW = an) |
| Taster 1–4 | – | Mux 0–3 | gegen 3V3/GND, Schwelle 512 |

**Mux-Kanalzuordnung**

| Kanal | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|---|
| Bedeutung | Taster 4 | Taster 3 | Taster 1 | Taster 2 | Sensor 1 | Sensor 2 | Sensor 3 | frei |

Ungenutzte Mux-Eingänge (5–7) auf GND legen, nicht floaten lassen.

**Taster → Steckdose (1:1, seit 22.12.2026, Issue #2):** Taster 1 schaltet
Steckdose 1, Taster 2 Steckdose 2, Taster 3 Steckdose 3 – jeweils 5 s halten.
Taster 4 ist für Pairing (5 s) / WLAN-Reset (12 s) reserviert und schaltet
keine Steckdose. Der Reset (12 s) löscht seit Firmware 0.1.3 SSID, Passwort
**und API-Token**; beim Neustart wird ein neuer Token erzeugt. Die alte
Firmware schaltete stattdessen Taster 2 → Relais 1,
Taster 3 → Relais 2, Taster 4 → Relais 3 (Taster 1 ohne Relaisfunktion); diese
Zuordnung wurde bewusst **nicht** übernommen, weil Taster 4 heute Pairing/Reset
auslöst. Die 5-s-Halteerkennung ist im Code (`buttons.*`, `standby.cpp`) noch
nicht mit echter Last am Gerät erprobt.

## Bring-up-Sketches (Pins verifizieren statt raten)

Jede Umgebung ist ein eigenes Mini-Programm:

```bash
~/.platformio/penv/bin/pio run -e muxscan    -t upload   # alle 8 Kanäle roh
~/.platformio/penv/bin/pio run -e adctest    -t upload   # Offset/RMS je Sensor
~/.platformio/penv/bin/pio run -e relaytest  -t upload   # Relais einzeln
~/.platformio/penv/bin/pio run -e buttontest -t upload   # Taster + 5-s-Halten
```

Erwartung bei `muxscan`: Kanäle 4–6 zeigen ~850, Kanäle 0–3 springen beim
Tastendruck über 512, Kanal 7 zeigt 0.

Erwartung bei `adctest` (Relais aus): `mean` ≈ 850, `rms` klein (< 3).

## Messverfahren

- Pro Kanal 48 Samples à 900 µs ≈ 43 ms ≈ 2 Netzperioden bei 50 Hz.
- Aus der Abweichung zum kalibrierten Nullpunkt wird der **Effektivwert (RMS)**
  gebildet – funktioniert für Wechsel- *und* Gleichstromlasten.
- Der Nullpunkt wird bei ausgeschaltetem Relais langsam nachgeführt
  (`OFFSET_TRACK_ALPHA`), das kompensiert die Temperaturdrift des ACS712.
- Beim Boot wird der Nullpunkt neu bestimmt (Relais sind aus, es fließt kein
  Strom) und gespeichert.
- `countsPerAmp` wird per Kalibrierung mit bekannter Last ermittelt
  (Standardwert 31,97 entspricht ACS712-20A / 100 mV pro Ampere). Der
  Sensor-Typ wird nicht weiter verfolgt; die Sensoren werden voraussichtlich
  durch ein genaueres Modell ersetzt (Issue #1 geschlossen).

**Grenzen:** ADC sättigt bei ~5,4 A (Offset 852 → 1023 Counts, 20-A-Annahme).
Auflösung nach Oversampling ~5–10 mA. Für feinere Messung wäre ein ADS1115
(16 bit, I2C) nötig – dann müssten die Select-Leitungen von D1/D2 auf D5/D4
umziehen (I2C braucht D1/D2).

## Konfiguration

Gespeichert in LittleFS unter `/config.json`:

| Feld | Bedeutung | Standard |
|---|---|---|
| `ssid` / `pass` | WLAN-Zugangsdaten | leer → Setup-Modus |
| `standby_ma[3]` | darunter gilt als Standby (**je Steckdose**) | 25 |
| `on_ma[3]` | darüber gilt als Betrieb (Hysterese, **je Steckdose**) | 60 |
| `timeout_s` | Standby-Zeit bis Abschaltung | 120 |
| `adc_offset[]` | Nullpunkt je Sensor | 852 |
| `counts_per_amp[]` | Kalibrierung je Sensor | 31,97 |

## API-Token

Seit v1.0.0 ist die API im Heimnetz **token-pflichtig**:

- Beim ersten Start erzeugt der ESP ein 32-stelliges Hex-Token und legt es
  in `/config.json` ab (`[cfg] neues API-Token erzeugt: …` im Serial-Log).
- **Ohne Token** erreichbar: `/api/info` (nur Basisinfo) und `/` (Seite).
- **Nur im Setup-WLAN** (eigener AP, WPA2-geschützt): `/api/pair` liefert
  das Token; alle Einrichtungs-Aufrufe (Scan, WLAN) sind dort ohne Token
  erlaubt.
- **Im Heimnetz**: alle `/api/*` außer `/api/info` brauchen den Header
  `X-Token: <token>` (oder `?token=<token>`).
- Die App holt das Token beim WLAN-Setup automatisch und zeigt es unter
  **Einstellungen → API-Token** an (zum Koppeln weiterer Handys).

Beispiel:

```bash
curl -H 'X-Token: <token>' http://192.168.0.50/api/status
curl -X POST -H 'X-Token: <token>' -H 'Content-Type: application/json' \
     -d '{"on":true}' http://192.168.0.50/api/socket/1
```

Fehlt das Token: `401 {"ok":false,"error":"Token fehlt oder falsch"}`.

## HTTP-API

| Methode | Pfad | Body / Parameter | Zweck |
|---|---|---|---|
| GET | `/` | – | Statusseite (Browser); im Setup-Modus holt sie den Token automatisch per `/api/pair` (kein Prompt), im Heimnetz fragt sie einmal nach dem Token |
| GET | `/api/info` | – | Firmware, Modus, IP |
| GET | `/api/status` | – | Alle Steckdosen + Einstellungen |
| POST | `/api/socket/1..3` | `{"on":true}` | Steckdose schalten |
| POST | `/api/config` | `{"standby_ma":25,"on_ma":60,"timeout_s":120}` | Schwellen/Timer für **alle** Steckdosen |
| POST | `/api/config` | `{"socket":2,"standby_ma":40,"on_ma":70}` | Schwellen für **eine** Steckdose |
| POST | `/api/config` | `{"standby_ma":[25,40,60],"on_ma":[60,70,90]}` | Schwellen je Steckdose (Array) |
| POST | `/api/calibrate` | `{"socket":1,"watts":60}` | Kalibrierung |
| GET | `/api/scan` | – | WLAN-Suche |
| POST | `/api/wifi` | `{"ssid":"…","pass":"…"}` | WLAN speichern + Neustart |
| POST | `/api/reset` | – | WLAN-Zugangsdaten **und API-Token** löschen; beim Neustart wird ein neuer Token erzeugt |

Beispiel:

```bash
curl http://192.168.4.1/api/status
curl -X POST http://192.168.4.1/api/socket/1 -H 'Content-Type: application/json' -d '{"on":true}'
curl -X POST http://192.168.4.1/api/calibrate -H 'Content-Type: application/json' -d '{"socket":1,"watts":60}'
```

## Modulaufbau

| Datei | Aufgabe |
|---|---|
| `main.cpp` | Setup/Loop, Zeitplanung, LED, Nullpunkt beim Start |
| `config.h` | Pins, Schwellen, Zeiten (zentral) |
| `mux.*` | CD74HC4051: Kanalwahl + Rohmessung |
| `buttons.*` | 4 Taster über Mux, Entprellung, 5-s-Halteerkennung |
| `relays.*` | 3 Relais, gestaffeltes Schalten, Mindestpause |
| `powermeter.*` | RMS-Messung, Offset-Nachführung, Kalibrierung |
| `standby.*` | Zustandsautomat der Standby-Abschaltung |
| `settings.*` | Konfiguration in LittleFS |
| `wificonfig.*` | Setup-AP mit Captive Portal / STA-Betrieb |
| `api.*` + `webui.h` | Webserver, JSON-API, Statusseite |
