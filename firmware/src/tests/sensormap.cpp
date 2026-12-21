// Bring-up: Zuordnung Mux-Kanal -> Steckdose ermitteln.
//
// Phasenfolge: alle aus -> Relais 1 -> alle aus -> Relais 2 -> alle aus
// -> Relais 3 -> (wieder von vorn). Durch die Rückkehr auf "alle aus"
// lässt sich Temperaturdrift der ACS712 von echtem Messsignal trennen.
//
// Vorgehen: eine deutliche Last (Lampe, Föhn) an EINE Steckdose stecken.
// Der Kanal, dessen Wert nur in der zugehörigen Phase steigt, gehört zu
// dieser Steckdose. Steigen alle drei gleich -> Sensoren messen gemeinsam.
#include <Arduino.h>
#include "config.h"
#include "mux.h"
#include "relays.h"

namespace {
constexpr uint32_t PHASE_MS = 10000;
constexpr uint32_t PRINT_MS = 1500;
constexpr uint8_t SEQUENCE[] = {0, 1, 0, 2, 0, 3};
constexpr uint8_t SAMPLES_PER_READ = 32;   // Mittelung -> ~0,2 Counts Rauschen

float baseline[8];
uint8_t sequenceIndex = 0;
uint8_t phase = 0;
uint32_t phaseStart = 0;
uint32_t lastPrint = 0;

// Mittelwert über mehrere Samples: macht auch kleine Lasten (7 W) sichtbar
float readChannel(uint8_t channel) {
  mux::select(channel);
  uint32_t sum = 0;
  for (uint8_t n = 0; n < SAMPLES_PER_READ; n++) {
    sum += analogRead(PIN_ADC);
    delayMicroseconds(SAMPLE_INTERVAL_US);
  }
  return static_cast<float>(sum) / SAMPLES_PER_READ;
}

void readAll(float* out) {
  for (uint8_t ch = 0; ch < 8; ch++) out[ch] = readChannel(ch);
}

void startPhase(uint8_t newPhase) {
  phase = newPhase;
  phaseStart = millis();

  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    relays::request(i, (phase != 0) && (phase == i + 1));
  }

  if (phase == 0) {
    Serial.println("\n=== Referenz: alle Relais AUS ===");
  } else {
    Serial.printf("\n=== Relais %u EIN ===\n", phase);
  }
}
}  // namespace

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("\n=== sensormap (gemittelt) ===");
  Serial.println("Last an EINE Steckdose stecken. Kanaele 0-3 = Taster, 4-7 = Sensoren.");

  mux::begin();
  relays::begin();

  startPhase(0);
  delay(2000);
  readAll(baseline);

  Serial.print("Referenz:");
  for (uint8_t ch = 0; ch < 8; ch++) Serial.printf(" %u=%6.1f", ch, baseline[ch]);
  Serial.println();
}

void loop() {
  relays::task();

  const uint32_t now = millis();

  if (now - phaseStart >= PHASE_MS) {
    sequenceIndex = (sequenceIndex + 1) % (sizeof(SEQUENCE) / sizeof(SEQUENCE[0]));
    startPhase(SEQUENCE[sequenceIndex]);
    lastPrint = 0;
  }

  if (now - lastPrint >= PRINT_MS) {
    lastPrint = now;

    float values[8];
    readAll(values);

    if (phase == 0) {
      Serial.print("AUS:");
    } else {
      Serial.printf("R%u:", phase);
    }
    for (uint8_t ch = 0; ch < 8; ch++) {
      Serial.printf(" %u=%6.1f(%+5.1f)", ch, values[ch], values[ch] - baseline[ch]);
    }
    Serial.println();
  }
}


