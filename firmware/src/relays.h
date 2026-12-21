#pragma once
// Drei Relais, active LOW, gestaffeltes Schalten
#include <Arduino.h>
#include "config.h"

namespace relays {

// Pins setzen, alle Relais AUS
void begin();

// Wunschzustand setzen; die Ausführung erfolgt gestaffelt in task()
void request(uint8_t idx, bool on);

// Wunschzustand für alle Steckdosen
void requestAll(bool on);

// Gestaffeltes Abarbeiten der Wünsche (zyklisch aufrufen)
void task();

// Tatsächlicher Relaiszustand
bool actual(uint8_t idx);

// Wunschzustand
bool desired(uint8_t idx);

}  // namespace relays
