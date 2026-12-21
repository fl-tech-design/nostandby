#!/usr/bin/env python3
"""Liest den seriellen Port für eine feste Zeit und schreibt das Log in eine Datei.

Aufruf:
    python3 tools/serial_log.py -t 30 -o /tmp/serial.log
"""
import argparse
import sys
import time

import serial


def main() -> int:
    parser = argparse.ArgumentParser(description="Serielles Log mitschreiben")
    parser.add_argument("-p", "--port", default="/dev/ttyUSB0")
    parser.add_argument("-b", "--baud", type=int, default=115200)
    parser.add_argument("-t", "--seconds", type=float, default=30)
    parser.add_argument("-o", "--out", default="/tmp/serial.log")
    args = parser.parse_args()

    try:
        port = serial.Serial(args.port, args.baud, timeout=1)
    except serial.SerialException as error:
        print(f"Port {args.port} nicht nutzbar: {error}", file=sys.stderr)
        return 1

    lines = []
    end = time.time() + args.seconds
    try:
        while time.time() < end:
            line = port.readline().decode("utf-8", "replace").rstrip()
            if line:
                lines.append(line)
    finally:
        port.close()

    with open(args.out, "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines))

    print(f"{len(lines)} Zeilen -> {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
