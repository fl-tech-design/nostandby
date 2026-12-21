#pragma once
// CD74HC4051: Kanalwahl und Rohmessung über A0
#include <Arduino.h>
#include "config.h"

namespace mux {

// Select-Leitungen als Ausgang initialisieren (Kanal 0)
void begin();

// Kanal 0..7 auswählen und Einschwingzeit abwarten
void select(uint8_t channel);

// Kanal auswählen und einen Rohwert lesen
uint16_t readRaw(uint8_t channel);

}  // namespace mux
