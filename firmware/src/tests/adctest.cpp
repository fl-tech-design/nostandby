// Bring-up: Messkette der ACS712 prüfen.
// Gibt Nullpunkt (Mittelwert) und RMS-Abweichung je Sensor aus.
// Relais bleiben AUS -> alle drei Sensoren müssen ~850 zeigen und RMS ~1..3.
// Danach Relais von Hand einschalten und Last anstecken.
#include <Arduino.h>
#include "config.h"
#include "mux.h"

namespace {
constexpr uint8_t SAMPLES = 200;  // mehr Samples -> feinere Auflösung im Test
}

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("\n=== adctest ===");
  Serial.println("Relais AUS lassen! Erwartung: ~850 counts, RMS klein.");
  mux::begin();
}

void loop() {
  for (uint8_t i = 0; i < 3; i++) {
    const uint8_t channel = MUX_CH_SENSOR[i];
    mux::select(channel);

    uint32_t sum = 0;
    uint32_t sumSq = 0;
    uint16_t minValue = 1023;
    uint16_t maxValue = 0;

    for (uint16_t n = 0; n < SAMPLES; n++) {
      const uint16_t sample = analogRead(PIN_ADC);
      sum += sample;
      sumSq += static_cast<uint32_t>(sample) * sample;
      if (sample < minValue) minValue = sample;
      if (sample > maxValue) maxValue = sample;
      delayMicroseconds(SAMPLE_INTERVAL_US);
    }

    const float mean = static_cast<float>(sum) / SAMPLES;
    const float meanSq = static_cast<float>(sumSq) / SAMPLES;
    const float rms = sqrtf(meanSq - mean * mean);

    Serial.printf("Sensor %u (Kanal %u): mean=%6.1f  rms=%5.2f  min=%4u  max=%4u\n",
                  i + 1, channel, mean, rms, minValue, maxValue);
  }
  Serial.println("---");
  delay(1000);
}
