#include "settings.h"

#include <LittleFS.h>
#include <ArduinoJson.h>

namespace settings {

Config cfg;

void defaults() {
  memset(&cfg, 0, sizeof(cfg));
  cfg.standbyMa = DEFAULT_STANDBY_MA;
  cfg.onMa = DEFAULT_ON_MA;
  cfg.timeoutS = DEFAULT_TIMEOUT_S;
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    cfg.adcOffset[i] = DEFAULT_ADC_OFFSET;
    cfg.countsPerAmp[i] = DEFAULT_COUNTS_PER_AMP;
  }
}

void begin() {
  LittleFS.begin();
  defaults();
  load();
  ensureToken();
  // Token auf der seriellen Schnittstelle ausgeben (nur lokaler USB-Zugriff)
  Serial.printf("[cfg] API-Token: %s\n", cfg.apiToken);
}

void ensureToken() {
  if (cfg.apiToken[0] != '\0') return;
  for (uint8_t i = 0; i < 16; i++) {
    snprintf(cfg.apiToken + i * 2, 3, "%02x", static_cast<uint8_t>(ESP.random() & 0xFF));
  }
  cfg.apiToken[32] = '\0';
  save();
  Serial.printf("[cfg] neues API-Token erzeugt: %s\n", cfg.apiToken);
}

bool load() {
  File file = LittleFS.open(CONFIG_PATH, "r");
  if (!file) return false;

  JsonDocument doc;
  const DeserializationError error = deserializeJson(doc, file);
  file.close();
  if (error) return false;

  strlcpy(cfg.ssid, doc["ssid"] | "", sizeof(cfg.ssid));
  strlcpy(cfg.pass, doc["pass"] | "", sizeof(cfg.pass));
  strlcpy(cfg.apiToken, doc["token"] | "", sizeof(cfg.apiToken));

  cfg.standbyMa = doc["standby_ma"] | DEFAULT_STANDBY_MA;
  cfg.onMa = doc["on_ma"] | DEFAULT_ON_MA;
  cfg.timeoutS = doc["timeout_s"] | DEFAULT_TIMEOUT_S;

  JsonArray offsets = doc["adc_offset"];
  JsonArray counts = doc["counts_per_amp"];
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    if (!offsets.isNull() && i < offsets.size()) {
      cfg.adcOffset[i] = offsets[i] | DEFAULT_ADC_OFFSET;
    }
    if (!counts.isNull() && i < counts.size()) {
      const float value = counts[i] | DEFAULT_COUNTS_PER_AMP;
      if (value > 0.1f) cfg.countsPerAmp[i] = value;
    }
  }

  // Plausibilität: onMa muss über standbyMa liegen (Hysterese)
  if (cfg.onMa <= cfg.standbyMa) cfg.onMa = cfg.standbyMa + 10;
  if (cfg.timeoutS < 10) cfg.timeoutS = 10;
  return true;
}

bool save() {
  JsonDocument doc;
  doc["ssid"] = cfg.ssid;
  doc["pass"] = cfg.pass;
  doc["token"] = cfg.apiToken;
  doc["standby_ma"] = cfg.standbyMa;
  doc["on_ma"] = cfg.onMa;
  doc["timeout_s"] = cfg.timeoutS;

  JsonArray offsets = doc["adc_offset"].to<JsonArray>();
  JsonArray counts = doc["counts_per_amp"].to<JsonArray>();
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    offsets.add(cfg.adcOffset[i]);
    counts.add(cfg.countsPerAmp[i]);
  }

  File file = LittleFS.open(CONFIG_PATH, "w");
  if (!file) return false;
  serializeJson(doc, file);
  file.close();
  return true;
}

void clearNetwork() {
  // WLAN-Zugangsdaten UND API-Token loeschen: nach dem Neustart wird ein neuer
  // Token erzeugt (ensureToken), die App muss sich neu paaren.
  cfg.ssid[0] = '\0';
  cfg.pass[0] = '\0';
  cfg.apiToken[0] = '\0';
  save();
}

}  // namespace settings
