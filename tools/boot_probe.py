#!/usr/bin/env python3
"""Resetet den ESP8266 und liest die Ausgabe bei mehreren Baudraten.

Hilft, zwischen "Bootloader haengt" (74880 Baud) und "App laeuft"
(115200 Baud) zu unterscheiden.

Aufruf:
    python3 tools/boot_probe.py
"""
import time

import serial

PORT = "/dev/ttyUSB0"


def probe(baud: int, seconds: float) -> list:
    port = serial.Serial(PORT, baud, timeout=0.5)
    # Reset auslösen: RTS = EN, DTR = GPIO0
    port.dtr = False
    port.rts = True
    time.sleep(0.2)
    port.rts = False
    time.sleep(0.1)

    lines = []
    end = time.time() + seconds
    while time.time() < end:
        raw = port.readline()
        if raw:
            lines.append(raw.decode("utf-8", "replace").rstrip())
    port.close()
    return lines


def main() -> int:
    print("--- 74880 Baud (Bootloader) ---")
    for line in probe(74880, 6):
        print(line)
    print("--- 115200 Baud (App) ---")
    for line in probe(115200, 12):
        print(line)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
