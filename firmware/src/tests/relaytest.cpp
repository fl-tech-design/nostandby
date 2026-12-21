// Bring-up: Relais einzeln durchschalten (ACHTUNG: 230 V nur mit Last testen!)
// Reihenfolge: 1 -> 2 -> 3 -> alle aus, jeweils 2 s Pause.
#include <Arduino.h>
#include "config.h"
#include "relays.h"

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("\n=== relaytest ===");
  Serial.println("Alle 2 s schaltet das naechste Relais.");
  relays::begin();
}

void loop() {
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    Serial.printf("Relais %u EIN\n", i + 1);
    relays::request(i, true);
    relays::task();
    delay(2000);

    Serial.printf("Relais %u AUS\n", i + 1);
    relays::request(i, false);
    relays::task();
    delay(2000);
  }

  Serial.println("--- Zyklus beendet, alle aus ---");
  relays::requestAll(false);
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    relays::task();
    delay(300);
  }
  delay(3000);
}
