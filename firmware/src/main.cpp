// =====================================================================
//  NoStandby – Steckdosenleiste mit Standby-Abschaltung
//  Wemos D1 Mini (ESP8266) | ACS712 x3 über CD74HC4051 | 3 Relais
// =====================================================================
#include <Arduino.h>

#include "api.h"
#include "buttons.h"
#include "config.h"
#include "discovery.h"
#include "mux.h"
#include "powermeter.h"
#include "relays.h"
#include "settings.h"
#include "standby.h"
#include "wificonfig.h"

namespace {
constexpr uint32_t MEASURE_INTERVAL_MS = 500;  // Strommessung (3 Kanäle)
constexpr uint32_t BUTTON_INTERVAL_MS = 20;    // Tasterabfrage

uint32_t lastMeasure = 0;
uint32_t lastButton = 0;
bool ledState = false;

void ledWrite(bool on) {
  const bool level = LED_ACTIVE_LOW ? !on : on;
  digitalWrite(PIN_LED, level ? HIGH : LOW);
  ledState = on;
}

void ledUpdate() {
  bool anyOn = false;
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    if (relays::actual(i)) anyOn = true;
  }
  if (anyOn != ledState) ledWrite(anyOn);
}

// Nullpunkt beim Start bestimmen: Relais sind aus, es kann kein Strom fließen
void calibrateOffsets() {
  powermeter::task();
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    const uint16_t measured = powermeter::meanRaw(i);
    if (measured > 100 && measured < ADC_SATURATION_LIMIT) {
      const uint16_t oldOffset = settings::cfg.adcOffset[i];
      powermeter::setOffset(i, measured);
      settings::cfg.adcOffset[i] = measured;
      if (abs(static_cast<int16_t>(measured) - static_cast<int16_t>(oldOffset)) > 2) {
        Serial.printf("[mess] Nullpunkt Steckdose %u: %u -> %u\n", i + 1, oldOffset, measured);
      }
    } else {
      Serial.printf("[mess] Steckdose %u: Rohwert %u unplausibel, alter Nullpunkt %u\n",
                    i + 1, measured, settings::cfg.adcOffset[i]);
    }
  }
  settings::save();
}
}  // namespace

bool pairingLatch = false;
bool resetLatch = false;

// Taster 4: 5 s = Pairing-Fenster (60 s), 12 s = WLAN-Zuruecksetzen (Setup-Modus)
void handleButton4() {
  const uint32_t hold = buttons::holdMs(3);

  if (hold == 0) {
    pairingLatch = false;
    resetLatch = false;
    return;
  }

  if (hold >= RESET_HOLD_MS && !resetLatch) {
    resetLatch = true;
    Serial.println(
        "[reset] WLAN-Zugangsdaten + API-Token loeschen -> Neustart im Setup-Modus");
    settings::clearNetwork();
    delay(300);
    ESP.restart();
  }

  if (hold >= BUTTON_HOLD_MS && !pairingLatch) {
    pairingLatch = true;
    api::startPairing(PAIRING_MS);
  }
}

void setup() {
  Serial.begin(115200);
  delay(100);
  Serial.printf("\n=== NoStandby %s ===\n", FW_VERSION);

  pinMode(PIN_LED, OUTPUT);
  ledWrite(false);

  settings::begin();
  mux::begin();
  relays::begin();
  buttons::begin();
  powermeter::begin();

  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    powermeter::setOffset(i, settings::cfg.adcOffset[i]);
    powermeter::setCountsPerAmp(i, settings::cfg.countsPerAmp[i]);
  }

  standby::begin();
  calibrateOffsets();

  Serial.printf("[cfg] Timer %lu s\n", static_cast<unsigned long>(settings::cfg.timeoutS));
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    Serial.printf("[cfg] Steckdose %u: Standby < %u mA, Betrieb > %u mA\n", i + 1,
                  settings::cfg.standbyMa[i], settings::cfg.onMa[i]);
  }

  wificonfig::begin();
  api::begin();
  discovery::begin();

  lastMeasure = millis();
  lastButton = millis();
}

void loop() {
  const uint32_t now = millis();

  if (now - lastButton >= BUTTON_INTERVAL_MS) {
    lastButton = now;
    buttons::task();
    handleButton4();
  }

  if (now - lastMeasure >= MEASURE_INTERVAL_MS) {
    lastMeasure = now;
    powermeter::task();
  }

  standby::task();
  relays::task();
  api::task();
  discovery::task();
  ledUpdate();

  delay(1);
}
