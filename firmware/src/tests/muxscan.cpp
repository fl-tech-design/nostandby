// Bring-up: alle 8 Mux-Kanäle roh ausgeben.
// Erwartung (aus der alten Firmware):
//   Kanal 0..3 = Taster (Wert springt beim Drücken über 512)
//   Kanal 4..6 = ACS712 (Wert ~850 im Leerlauf)
//   Kanal 7    = unbelegt (0)
#include <Arduino.h>
#include "config.h"
#include "mux.h"

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("\n=== muxscan ===");
  Serial.println("Kanaele: 0..3 = Taster, 4..6 = ACS712, 7 = frei");
  mux::begin();
}

void loop() {
  Serial.print("Kanal:");
  for (uint8_t ch = 0; ch < 8; ch++) {
    const uint16_t value = mux::readRaw(ch);
    Serial.printf(" %u=%4u", ch, value);
  }
  Serial.println();
  delay(400);
}
