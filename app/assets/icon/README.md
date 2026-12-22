# App-Icon – Quelle

`app_icon.png` (256 × 256) ist die **Quelldatei** für das App-Icon. Daraus
werden die Android-Größen erzeugt:

| Datei | Größe |
|---|---|
| `android/app/src/main/res/mipmap-mdpi/ic_launcher.png` | 48 × 48 |
| `android/app/src/main/res/mipmap-hdpi/ic_launcher.png` | 72 × 72 |
| `android/app/src/main/res/mipmap-xhdpi/ic_launcher.png` | 96 × 96 |
| `android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png` | 144 × 144 |
| `android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png` | 192 × 192 |

Erzeugen (ImageMagick):

```bash
cd app
for pair in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  d=${pair%%:*}; s=${pair##*:}
  convert assets/icon/app_icon.png -resize ${s}x${s} -strip \
    PNG32:android/app/src/main/res/mipmap-$d/ic_launcher.png
done
```

## Herkunft

- Erstellt mit **Qwen-Image** (KI-Bildgenerator), anschließend manuell
  überarbeitet.
- Das Bild ist Teil dieses Repos und steht wie der Rest unter der MIT-Lizenz
  (siehe `LICENSE` im Repo-Root).
- Die Quelle hat **keinen transparenten Hintergrund** (RGB). Für ein adaptives
  Icon (Android 8+, rundes Zuschneiden) wäre eine Version mit Transparenz
  nötig, idealerweise 1024 × 1024.
