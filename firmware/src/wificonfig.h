#pragma once
// WLAN-Verwaltung: Setup-Modus (eigener AP + Captive Portal) oder STA-Betrieb
#include <Arduino.h>

namespace wificonfig {

enum class Mode : uint8_t { SETUP, STA };

void begin();

// Zyklisch aufrufen: DNS im Setup-Modus, Reconnect, geplanter Neustart
void task();

Mode mode();
bool connected();
String ip();
int32_t rssi();

// Setup-Modus (Access Point) starten/beenden
void startSetup();
void stopSetup();

// Nach dem Senden der HTTP-Antwort neu starten
void rebootSoon(uint32_t delayMs = 1500);

}  // namespace wificonfig
