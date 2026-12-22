import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../device.dart';
import '../device_qr.dart';

/// Zeigt den QR-Code einer Steckdose zum Weitergeben an ein zweites Handy.
class DeviceQrScreen extends StatelessWidget {
  const DeviceQrScreen({super.key, required this.device});

  final NoStandbyDevice device;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final String data = DeviceQr.encode(device);

    return Scaffold(
      appBar: AppBar(title: const Text('Steckdose teilen')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: <Widget>[
                  Text(
                    device.label,
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    device.shortHost,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  // Weißer Hintergrund: dunkles Theme würde QR-Codes unlesbar machen
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: QrImageView(
                      data: data,
                      version: QrVersions.auto,
                      size: 240,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Auf dem zweiten Handy: Reiter Steckdosen → „＋" → '
                    'QR-Code scannen.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Beide Handys müssen nicht im gleichen WLAN sein – die '
                    'Adresse gilt aber nur im Heimnetz der Steckdose.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Der Code enthält den API-Token im Klartext',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: scheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Nicht weitergeben und keine Screenshots davon machen. '
                    'Der Token erlaubt das Schalten aller Steckdosen am Gerät. '
                    'Nach einem WLAN-Reset (Taster 4, 12 s) erzeugt die '
                    'Firmware ein neues Token – dieser Code ist dann ungültig.',
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
