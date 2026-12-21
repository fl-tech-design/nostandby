#include "relays.h"

namespace relays {

namespace {
bool stateActual[SOCKET_COUNT];
bool stateDesired[SOCKET_COUNT];
uint32_t lastChange[SOCKET_COUNT];
uint32_t lastAnyChange = 0;

void writePin(uint8_t idx, bool on) {
  digitalWrite(PIN_RELAY[idx], RELAY_ACTIVE_LOW ? (on ? LOW : HIGH) : (on ? HIGH : LOW));
}
}  // namespace

void begin() {
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    // Wichtig: erst Pegel setzen, dann als Ausgang schalten (kein Prellen)
    writePin(i, false);
    pinMode(PIN_RELAY[i], OUTPUT);
    writePin(i, false);
    stateActual[i] = false;
    stateDesired[i] = false;
    lastChange[i] = 0;
  }
}

void request(uint8_t idx, bool on) {
  if (idx >= SOCKET_COUNT) return;
  stateDesired[idx] = on;
}

void requestAll(bool on) {
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) request(i, on);
}

void task() {
  uint32_t now = millis();
  // nur ein Relais pro RELAY_STAGGER_MS umschalten (Stromspitzen vermeiden)
  if (now - lastAnyChange < RELAY_STAGGER_MS) return;

  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    if (stateDesired[i] == stateActual[i]) continue;
    if (now - lastChange[i] < RELAY_MIN_GAP_MS) continue;

    writePin(i, stateDesired[i]);
    stateActual[i] = stateDesired[i];
    lastChange[i] = now;
    lastAnyChange = now;
    return;  // nächste Umschaltung im nächsten Zyklus
  }
}

bool actual(uint8_t idx) {
  return (idx < SOCKET_COUNT) ? stateActual[idx] : false;
}

bool desired(uint8_t idx) {
  return (idx < SOCKET_COUNT) ? stateDesired[idx] : false;
}

}  // namespace relays
