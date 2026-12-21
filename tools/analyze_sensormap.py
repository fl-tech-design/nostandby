#!/usr/bin/env python3
"""Wertet ein sensormap-Log aus: Mittelwert je Phase und Kanal.

Aufruf:
    python3 tools/analyze_sensormap.py /tmp/sensormap.log
"""
import re
import sys
from collections import defaultdict

PATTERN = re.compile(r"^(AUS|R\d):(.*)$")
CHANNEL = re.compile(r"(\d+)=\s*(-?[\d.]+)\(")


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else "/tmp/sensormap.log"

    sums = defaultdict(lambda: defaultdict(list))
    for line in open(path, encoding="utf-8"):
        match = PATTERN.match(line.strip())
        if not match:
            continue
        phase = match.group(1)
        for channel, value in CHANNEL.findall(match.group(2)):
            sums[phase][int(channel)].append(float(value))

    if not sums:
        print("Keine Messwerte im Log gefunden.")
        return 1

    phases = sorted(sums.keys(), key=lambda p: (p != "AUS", p))
    channels = sorted({ch for phase in sums for ch in sums[phase]})

    # Referenz = Mittelwert aller AUS-Phasen
    reference = {}
    for channel in channels:
        values = [v for phase in phases if phase == "AUS" for v in sums[phase][channel]]
        reference[channel] = sum(values) / len(values) if values else 0.0

    print(f"Log: {path}")
    print(f"Referenz (alle Relais aus): "
          + "  ".join(f"{ch}={reference[ch]:.1f}" for ch in channels))
    print()
    print(f"{'Phase':>5} {'n':>4} " + " ".join(f"K{ch:<2} (delta)" for ch in channels))
    print("-" * (14 + 13 * len(channels)))

    for phase in phases:
        counts = {ch: len(sums[phase][ch]) for ch in channels}
        parts = []
        for channel in channels:
            values = sums[phase][channel]
            if not values:
                parts.append("   -   (   -) ")
                continue
            mean = sum(values) / len(values)
            parts.append(f"{mean:6.1f} ({mean - reference[channel]:+5.1f})")
        print(f"{phase:>5} {max(counts.values()):>4} " + " ".join(parts))

    print()
    print("Deutung: Steigt in Phase R<n> genau ein Kanal deutlich, gehoert er")
    print("zu Steckdose n. Steigen alle gleich -> Sensoren sehen dasselbe Feld.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
