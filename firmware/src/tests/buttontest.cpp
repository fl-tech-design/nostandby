// Bring-up: Taster prüfen (über Mux) inkl. 5-s-Halteerkennung.
#include <Arduino.h>
#include "buttons.h"
#include "config.h"
#include "mux.h"

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("\n=== buttontest ===");
  Serial.println("Taste 5 s halten -> Ereignis. Rohwerte der Mux-Kanaele 0..3:");
  mux::begin();
  buttons::begin();
}

void loop() {
  buttons::task();

  Serial.print("Taster:");
  for (uint8_t i = 0; i < 4; i++) {
    Serial.printf(" %u=%u(%4u)", i + 1, buttons::pressed(i) ? 1 : 0,
                  mux::readRaw(MUX_CH_BUTTON[i]));
    if (buttons::holdEvent(i)) {
      Serial.printf("\n>>> HALTEN erkannt: Taster %u\n", i + 1);
    }
  }
  Serial.println();
  delay(100);
}
