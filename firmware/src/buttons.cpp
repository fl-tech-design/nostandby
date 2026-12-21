#include "buttons.h"
#include "mux.h"

namespace buttons {

namespace {
constexpr uint8_t BUTTON_COUNT = 4;

bool stableState[BUTTON_COUNT];
uint8_t changeCount[BUTTON_COUNT];
uint32_t pressStart[BUTTON_COUNT];
bool holdFired[BUTTON_COUNT];
bool holdFlag[BUTTON_COUNT];

void sample(uint8_t idx) {
  bool raw = mux::readRaw(MUX_CH_BUTTON[idx]) >= BUTTON_ADC_THRESHOLD;

  if (raw == stableState[idx]) {
    changeCount[idx] = 0;
    return;
  }
  if (++changeCount[idx] < BUTTON_DEBOUNCE_COUNT) return;

  changeCount[idx] = 0;
  stableState[idx] = raw;
  holdFired[idx] = false;
  if (raw) pressStart[idx] = millis();
}
}  // namespace

void begin() {
  for (uint8_t i = 0; i < BUTTON_COUNT; i++) {
    stableState[i] = false;
    changeCount[i] = 0;
    pressStart[i] = 0;
    holdFired[i] = false;
    holdFlag[i] = false;
  }
}

void task() {
  uint32_t now = millis();
  for (uint8_t i = 0; i < BUTTON_COUNT; i++) {
    sample(i);
    if (stableState[i] && !holdFired[i] && (now - pressStart[i] >= BUTTON_HOLD_MS)) {
      holdFired[i] = true;
      holdFlag[i] = true;
    }
  }
}

bool pressed(uint8_t idx) {
  return (idx < BUTTON_COUNT) ? stableState[idx] : false;
}

bool holdEvent(uint8_t idx) {
  if (idx >= BUTTON_COUNT) return false;
  bool value = holdFlag[idx];
  holdFlag[idx] = false;
  return value;
}

uint32_t holdMs(uint8_t idx) {
  if (idx >= BUTTON_COUNT || !stableState[idx]) return 0;
  return millis() - pressStart[idx];
}

}  // namespace buttons
