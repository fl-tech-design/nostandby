#pragma once
// Persistente Konfiguration (LittleFS: /config.json)
#include <Arduino.h>
#include "config.h"

namespace settings {

struct Config {
  char ssid[33];                        // WLAN, das der ESP nutzen soll (leer = Setup-Modus)
  char pass[65];
  char apiToken[33];                    // Hex-Token fuer API-Zugriff (leer = noch nicht erzeugt)
  uint16_t standbyMa[SOCKET_COUNT];     // darunter: Standby (je Steckdose)
  uint16_t onMa[SOCKET_COUNT];          // darüber: Gerät läuft (Hysterese, je Steckdose)
  uint32_t timeoutS;                    // Standby-Zeit bis Abschaltung
  uint16_t adcOffset[SOCKET_COUNT];     // Nullpunkt je Sensor
  float countsPerAmp[SOCKET_COUNT];     // Kalibrierung je Sensor
};

extern Config cfg;

void begin();          // LittleFS öffnen, Defaults laden, config.json einlesen
void defaults();       // Werkswerte in cfg
bool load();           // aus /config.json
bool save();           // nach /config.json

// WLAN-Zugangsdaten löschen (zurück in den Setup-Modus)
void clearNetwork();

// API-Token sicherstellen: beim ersten Start erzeugen und speichern
void ensureToken();

}  // namespace settings
