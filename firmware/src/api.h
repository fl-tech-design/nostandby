#pragma once
// HTTP-API (JSON) + Web-Oberfläche
#include <Arduino.h>

namespace api {

void begin();

// Zyklisch aufrufen (Webserver + geplante Neustarts)
void task();

}  // namespace api
