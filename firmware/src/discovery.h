#pragma once
// UDP-Discovery: die App findet das Gerät ohne IP-Kenntnis.
//
// Die App schickt ein UDP-Broadcast "NOSTANDBY?" an Port DISCOVERY_PORT,
// das Gerät antwortet mit einem kleinen JSON (ip, fw, host).
#include <Arduino.h>

namespace discovery {

void begin();

// Zyklisch aufrufen (UDP-Pakete beantworten)
void task();

}  // namespace discovery
