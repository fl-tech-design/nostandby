#pragma once
// HTTP-API (JSON) + Web-Oberfläche
#include <Arduino.h>

namespace api {

void begin();

// Zyklisch aufrufen (Webserver + geplante Neustarts)
void task();

// Pairing-Fenster: fuer die Dauer sind API und /api/pair ohne Token erlaubt.
// Wird durch 5 s Halten von Taster 4 ausgeloest (physischer Zugriff noetig).
void startPairing(uint32_t durationMs = 60000);
bool pairingActive();

}  // namespace api

