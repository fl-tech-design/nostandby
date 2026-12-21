#include "powermeter.h"
#include "mux.h"

namespace powermeter {

namespace {
float sRms[SOCKET_COUNT];
float sAmps[SOCKET_COUNT];
float sWatts[SOCKET_COUNT];
uint16_t sMean[SOCKET_COUNT];
uint16_t sOffset[SOCKET_COUNT];
float sCountsPerAmp[SOCKET_COUNT];
bool sSaturated[SOCKET_COUNT];

void measureChannel(uint8_t idx) {
  mux::select(MUX_CH_SENSOR[idx]);

  const uint16_t off = sOffset[idx];
  uint32_t sum = 0;
  uint32_t sumSq = 0;
  uint16_t atLimit = 0;

  for (uint8_t n = 0; n < SAMPLES_PER_CHANNEL; n++) {
    uint16_t sample = analogRead(PIN_ADC);
    if (sample >= ADC_SATURATION_LIMIT) atLimit++;
    sum += sample;
    const int32_t delta = static_cast<int32_t>(sample) - static_cast<int32_t>(off);
    sumSq += static_cast<uint32_t>(delta * delta);
    delayMicroseconds(SAMPLE_INTERVAL_US);
  }

  sMean[idx] = static_cast<uint16_t>(sum / SAMPLES_PER_CHANNEL);
  sRms[idx] = sqrtf(static_cast<float>(sumSq) / SAMPLES_PER_CHANNEL);
  sSaturated[idx] = (atLimit > SAMPLES_PER_CHANNEL / 10);

  const float cpa = (sCountsPerAmp[idx] > 0.1f) ? sCountsPerAmp[idx] : DEFAULT_COUNTS_PER_AMP;
  sAmps[idx] = sRms[idx] / cpa;
  sWatts[idx] = sAmps[idx] * MAINS_VOLTAGE;
}
}  // namespace

void begin() {
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    sRms[i] = 0;
    sAmps[i] = 0;
    sWatts[i] = 0;
    sMean[i] = DEFAULT_ADC_OFFSET;
    sOffset[i] = DEFAULT_ADC_OFFSET;
    sCountsPerAmp[i] = DEFAULT_COUNTS_PER_AMP;
    sSaturated[i] = false;
  }
}

void task() {
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    measureChannel(i);
  }
}

float amps(uint8_t idx) { return (idx < SOCKET_COUNT) ? sAmps[idx] : 0.0f; }
float watts(uint8_t idx) { return (idx < SOCKET_COUNT) ? sWatts[idx] : 0.0f; }
float rmsCounts(uint8_t idx) { return (idx < SOCKET_COUNT) ? sRms[idx] : 0.0f; }
uint16_t offset(uint8_t idx) { return (idx < SOCKET_COUNT) ? sOffset[idx] : DEFAULT_ADC_OFFSET; }
uint16_t meanRaw(uint8_t idx) { return (idx < SOCKET_COUNT) ? sMean[idx] : 0; }
bool saturated(uint8_t idx) { return (idx < SOCKET_COUNT) ? sSaturated[idx] : false; }

void setOffset(uint8_t idx, uint16_t value) {
  if (idx < SOCKET_COUNT) sOffset[idx] = value;
}

void setCountsPerAmp(uint8_t idx, float value) {
  if (idx < SOCKET_COUNT && value > 0.1f) sCountsPerAmp[idx] = value;
}

float countsPerAmp(uint8_t idx) {
  return (idx < SOCKET_COUNT) ? sCountsPerAmp[idx] : DEFAULT_COUNTS_PER_AMP;
}

bool calibrate(uint8_t idx, float referenceAmps) {
  if (idx >= SOCKET_COUNT || referenceAmps <= 0.05f) return false;

  // frisch messen, damit der Wert zur aktuellen Last passt
  measureChannel(idx);

  if (sSaturated[idx]) return false;                 // Messbereich überschritten
  if (sRms[idx] < 2.0f) return false;                // Signal zu klein -> unbrauchbar

  const float cpa = sRms[idx] / referenceAmps;
  if (cpa < 1.0f || cpa > 500.0f) return false;      // unplausibel

  sCountsPerAmp[idx] = cpa;
  return true;
}

void trackOffset(uint8_t idx) {
  if (idx >= SOCKET_COUNT || sSaturated[idx]) return;
  const float next = sOffset[idx] * (1.0f - OFFSET_TRACK_ALPHA) + sMean[idx] * OFFSET_TRACK_ALPHA;
  sOffset[idx] = static_cast<uint16_t>(next + 0.5f);
}

}  // namespace powermeter
