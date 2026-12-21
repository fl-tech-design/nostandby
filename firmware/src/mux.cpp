#include "mux.h"

namespace mux {

void begin() {
  for (uint8_t i = 0; i < 3; i++) {
    digitalWrite(PIN_MUX_S[i], LOW);
    pinMode(PIN_MUX_S[i], OUTPUT);
  }
  select(0);
}

void select(uint8_t channel) {
  for (uint8_t i = 0; i < 3; i++) {
    digitalWrite(PIN_MUX_S[i], (channel >> i) & 0x01);
  }
  delayMicroseconds(MUX_SETTLE_US);
}

uint16_t readRaw(uint8_t channel) {
  select(channel);
  return analogRead(PIN_ADC);
}

}  // namespace mux
