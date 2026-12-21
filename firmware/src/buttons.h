#pragma once
// Vier Taster, gelesen über den CD74HC4051 (Kanäle 0..3)
#include <Arduino.h>
#include "config.h"

namespace buttons {

void begin();

// Zyklisch aufrufen: liest alle vier Taster und erkennt Haltezeiten
void task();

// Aktueller (entprellter) Zustand
bool pressed(uint8_t idx);

// Einmaliges Ereignis: Taste wurde BUTTON_HOLD_MS lang gehalten
bool holdEvent(uint8_t idx);

// Wie lange wird die Taste aktuell gehalten (0 = nicht gedrückt)
uint32_t holdMs(uint8_t idx);

}  // namespace buttons
