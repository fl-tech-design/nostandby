#!/usr/bin/env python3
"""Robuster Flash-Dump des Wemos D1 Mini über usbipd.

Über usbip kommt es bei großen Lesevorgängen zu Datenfehlern
("Corrupt data, expected 0x1000 bytes"). Dieses Skript liest blockweise,
wiederholt fehlerhafte Blöcke und halbiert sie notfalls, bis sie passen.

Aufruf:
    python3 tools/dump_flash.py [ausgabedatei]
"""
import os
import subprocess
import sys
import time

ESPTOOL = os.path.expanduser("~/.platformio/packages/tool-esptoolpy/esptool.py")
PYTHON = os.path.expanduser("~/.platformio/penv/bin/python")
PORT = os.environ.get("PORT", "/dev/ttyUSB0")
BAUD = os.environ.get("BAUD", "115200")
TOTAL = 4 * 1024 * 1024      # 4 MB Flash
BLOCK = 64 * 1024            # Startgröße je Lesevorgang
MIN_BLOCK = 4096             # kleinste Einheit, danach wird aufgegeben

data = bytearray(TOTAL)
done = 0


def read_block(offset, size, path, attempts=3):
    cmd = [
        PYTHON, ESPTOOL,
        "--port", PORT, "--baud", BAUD,
        "read_flash", hex(offset), hex(size), path,
    ]
    for _ in range(attempts):
        if os.path.exists(path):
            os.remove(path)
        result = subprocess.run(cmd, capture_output=True, text=True)
        if result.returncode == 0 and os.path.exists(path) and os.path.getsize(path) == size:
            return True
        time.sleep(0.4)
    return False


def read_range(offset, size):
    """Liest einen Bereich; bei Fehlern halbieren und erneut versuchen."""
    global done
    tmp = f"/tmp/_dump_{offset:06x}_{size}.bin"

    if read_block(offset, size, tmp):
        with open(tmp, "rb") as handle:
            data[offset:offset + size] = handle.read()
        os.remove(tmp)
        done += size
        print(f"  ok   0x{offset:06x} +{size:>6} B   "
              f"({done * 100 // TOTAL:3d} %)", flush=True)
        return True

    if size <= MIN_BLOCK:
        print(f"  FEHLER 0x{offset:06x} ({size} B) - Block bleibt leer", flush=True)
        return False

    half = size // 2
    print(f"  halbiere 0x{offset:06x} ({size} B)", flush=True)
    first = read_range(offset, half)
    second = read_range(offset + half, size - half)
    return first and second


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser(
        "~/arduino_backups/wemos_original.bin")
    os.makedirs(os.path.dirname(out), exist_ok=True)

    print(f"Port {PORT}, Baud {BAUD}, {TOTAL // 1024} KB -> {out}", flush=True)
    print("Abbruch mit Ctrl+C ist jederzeit möglich (nichts wird geflasht).", flush=True)

    started = time.time()
    offset = 0
    while offset < TOTAL:
        read_range(offset, min(BLOCK, TOTAL - offset))
        offset += BLOCK

    with open(out, "wb") as handle:
        handle.write(data)

    filled = sum(1 for byte in data if byte != 0xFF)
    print(f"\nFertig in {time.time() - started:.0f} s: {out}", flush=True)
    print(f"Geschrieben: {os.path.getsize(out)} Bytes, "
          f"davon {filled} Bytes ungleich 0xFF", flush=True)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\nAbgebrochen.", flush=True)
        sys.exit(1)
