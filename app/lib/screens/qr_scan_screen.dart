import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../wifi_qr.dart';

/// Kamera-Bildschirm: liest den WLAN-QR-Code des Routers und gibt die
/// Zugangsdaten per [Navigator.pop] zurück.
///
/// Nur auf Android verfügbar – das Paket `mobile_scanner` unterstützt
/// Linux/Windows nicht, deshalb wird der Aufruf im Setup-Screen begrenzt.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  bool _done = false;
  String? _message;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_done) return;

    String? raw;
    for (final Barcode barcode in capture.barcodes) {
      final String? value = barcode.rawValue;
      if (value != null && value.isNotEmpty) {
        raw = value;
        break;
      }
    }
    if (raw == null) return;

    final WifiCredentials? credentials = WifiQr.parse(raw);
    if (credentials == null) {
      // Kein WLAN-QR (z.B. Produkt- oder Link-Code) -> weiter scannen lassen
      if (mounted && _message == null) {
        setState(() => _message =
            'Das ist kein WLAN-QR-Code. Bitte den Code vom Router scannen.');
      }
      return;
    }

    _done = true;
    await _controller.stop();
    if (!mounted) return;
    Navigator.of(context).pop(credentials);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('QR-Code scannen'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Taschenlampe',
            onPressed: () => unawaited(_controller.toggleTorch()),
            icon: const Icon(Icons.flashlight_on),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (BuildContext context, MobileScannerException error) =>
                _ScannerError(error: error),
          ),
          IgnorePointer(
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    _message ??
                        'QR-Code vom Router (Rückseite oder Router-App) in den '
                            'Rahmen halten.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Container(
                      width: 240,
                      height: 240,
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.white70, width: 2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 48),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hinweis, wenn die Kamera nicht startet (z.B. Berechtigung verweigert).
class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.error});

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final bool denied =
        error.errorCode == MobileScannerErrorCode.permissionDenied;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.no_photography, color: Colors.white, size: 48),
            const SizedBox(height: 12),
            Text(
              denied
                  ? 'Die App darf nicht auf die Kamera zugreifen. Bitte in den '
                      'Android-Einstellungen die Kamera-Berechtigung erlauben '
                      'und den Scan erneut starten.'
                  : 'Kamera nicht verfügbar (${error.errorCode.name}). '
                      'Bitte WLAN-Name und Passwort von Hand eingeben.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}
