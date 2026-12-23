#include "api.h"

#include <ArduinoJson.h>
#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>

#include <functional>

#include "config.h"
#include "powermeter.h"
#include "relays.h"
#include "settings.h"
#include "standby.h"
#include "webui.h"
#include "wificonfig.h"

namespace api {

namespace {
ESP8266WebServer server(80);
uint32_t pairingUntil = 0;

void sendJson(JsonDocument& doc, int code = 200) {
  String out;
  serializeJson(doc, out);
  server.sendHeader("Access-Control-Allow-Origin", "*");
  server.sendHeader("Cache-Control", "no-store");
  server.send(code, "application/json", out);
}

void sendError(int code, const char* message) {
  JsonDocument doc;
  doc["ok"] = false;
  doc["error"] = message;
  sendJson(doc, code);
}

float round1(float value) {
  return roundf(value * 10.0f) / 10.0f;
}

bool authorized() {
  // Im Setup-Modus (eigener AP, WPA2-geschuetzt) ist kein Token noetig:
  // dort laufen nur die Einrichtungs-Aufrufe (Scan, WLAN, Pairing).
  if (wificonfig::mode() == wificonfig::Mode::SETUP) return true;

  // Pairing-Fenster (per Taster 4 ausgeloest): 60 s ohne Token
  if (pairingActive()) return true;

  const String header = server.header("X-Token");
  if (header.length() > 0 && header == settings::cfg.apiToken) return true;
  if (server.hasArg("token") && server.arg("token") == settings::cfg.apiToken) return true;
  return false;
}

// Registriert einen Handler, der ein gueltiges Token verlangt
void addProtected(const char* path, HTTPMethod method, std::function<void()> handler) {
  server.on(path, method, [handler]() {
    if (!authorized()) {
      sendError(401, "Token fehlt oder falsch");
      return;
    }
    handler();
  });
}

// Pairing: liefert das Token - im Setup-Modus oder im Pairing-Fenster
void handlePair() {
  if (wificonfig::mode() != wificonfig::Mode::SETUP && !pairingActive()) {
    sendError(403, "Pairing nur im Setup-Modus oder im Pairing-Fenster (Taster 4, 5 s)");
    return;
  }
  JsonDocument out;
  out["ok"] = true;
  out["token"] = settings::cfg.apiToken;
  sendJson(out);
}

void handleRoot() {
  server.send_P(200, "text/html; charset=utf-8", WEBUI_HTML);
}

void handleInfo() {
  JsonDocument doc;
  doc["fw"] = FW_VERSION;
  doc["mode"] = (wificonfig::mode() == wificonfig::Mode::SETUP) ? "setup" : "sta";
  doc["ssid"] = (wificonfig::mode() == wificonfig::Mode::SETUP) ? AP_SSID : settings::cfg.ssid;
  doc["ip"] = wificonfig::ip();
  doc["hostname"] = HOSTNAME;
  doc["sockets"] = SOCKET_COUNT;
  doc["mains_v"] = MAINS_VOLTAGE;
  sendJson(doc);
}

void handleStatus() {
  JsonDocument doc;
  doc["fw"] = FW_VERSION;
  doc["mode"] = (wificonfig::mode() == wificonfig::Mode::SETUP) ? "setup" : "sta";
  doc["ip"] = wificonfig::ip();
  doc["rssi"] = wificonfig::rssi();
  doc["uptime_s"] = millis() / 1000UL;
  // Kompatibilitaet (App <= 0.4.1): globale Schwellen = Steckdose 1.
  // Die Werte je Steckdose stehen zusaetzlich in jedem Socket-Objekt.
  doc["standby_ma"] = settings::cfg.standbyMa[0];
  doc["on_ma"] = settings::cfg.onMa[0];
  doc["timeout_s"] = settings::cfg.timeoutS;
  doc["pairing"] = pairingActive();

  JsonArray list = doc["sockets"].to<JsonArray>();
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    const standby::Info info = standby::info(i);
    const bool relayOn = relays::actual(i);
    JsonObject entry = list.add<JsonObject>();
    entry["id"] = i + 1;
    entry["relay"] = relayOn;
    entry["state"] = info.stateName;
    entry["reason"] = info.reason;
    entry["left_s"] = info.secondsLeft;
    entry["standby_ma"] = settings::cfg.standbyMa[i];
    entry["on_ma"] = settings::cfg.onMa[i];
    // Bei ausgeschaltetem Relais kann kein Strom fliessen -> 0 anzeigen.
    // (Der Messwert waere sonst nur Nullpunkt-Drift/Geisterstrom.)
    entry["ma"] = relayOn ? round1(powermeter::amps(i) * 1000.0f) : 0.0;
    entry["w"] = relayOn ? round1(powermeter::watts(i)) : 0.0;
    entry["raw"] = powermeter::meanRaw(i);
    entry["offset"] = powermeter::offset(i);
    entry["cpa"] = round1(powermeter::countsPerAmp(i) * 100.0f) / 100.0f;
    entry["sat"] = powermeter::saturated(i);
  }
  sendJson(doc);
}

void handleSocket(uint8_t idx) {
  bool on = false;

  if (server.hasArg("on")) {
    const String value = server.arg("on");
    on = (value == "1" || value.equalsIgnoreCase("true"));
  } else if (server.hasArg("plain")) {
    JsonDocument doc;
    if (deserializeJson(doc, server.arg("plain"))) {
      sendError(400, "ungueltiges JSON");
      return;
    }
    if (doc["on"].isNull()) {
      sendError(400, "Feld 'on' fehlt");
      return;
    }
    on = doc["on"].as<bool>();
  } else {
    sendError(400, "Feld 'on' fehlt");
    return;
  }

  standby::setManual(idx, on, on ? "api_on" : "api_off");

  JsonDocument out;
  out["ok"] = true;
  out["id"] = idx + 1;
  out["on"] = on;
  sendJson(out);
}

// Liest einen Schwellenwert: einzelne Zahl (gilt fuer alle bzw. fuer die
// gewaehlte Steckdose) oder Array je Steckdose. Fehlt der Wert, bleibt der
// bisherige erhalten.
uint16_t thresholdFrom(JsonVariant value, uint8_t idx, uint16_t current) {
  if (value.isNull()) return current;
  if (value.is<JsonArray>()) {
    JsonArray list = value.as<JsonArray>();
    return (idx < list.size()) ? (list[idx] | current) : current;
  }
  return value.as<uint16_t>();
}

void handleConfig() {
  JsonDocument doc;
  if (deserializeJson(doc, server.arg("plain"))) {
    sendError(400, "ungueltiges JSON");
    return;
  }

  // socket = 1..3 aendert nur diese Steckdose, ohne socket alle drei.
  const int target = doc["socket"] | 0;
  if (target < 0 || target > SOCKET_COUNT) {
    sendError(400, "socket muss 1..3 sein");
    return;
  }

  const JsonVariant standbyValue = doc["standby_ma"];
  const JsonVariant onValue = doc["on_ma"];

  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    if (target != 0 && (target - 1) != i) continue;

    settings::cfg.standbyMa[i] = thresholdFrom(standbyValue, i, settings::cfg.standbyMa[i]);
    settings::cfg.onMa[i] = thresholdFrom(onValue, i, settings::cfg.onMa[i]);

    if (settings::cfg.onMa[i] <= settings::cfg.standbyMa[i]) {
      settings::cfg.onMa[i] = settings::cfg.standbyMa[i] + 10;
    }
  }

  if (!doc["timeout_s"].isNull()) settings::cfg.timeoutS = doc["timeout_s"].as<uint32_t>();
  if (settings::cfg.timeoutS < 10) settings::cfg.timeoutS = 10;

  if (!settings::save()) {
    sendError(500, "Speichern fehlgeschlagen");
    return;
  }

  JsonDocument out;
  out["ok"] = true;
  JsonArray standbyOut = out["standby_ma"].to<JsonArray>();
  JsonArray onOut = out["on_ma"].to<JsonArray>();
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    standbyOut.add(settings::cfg.standbyMa[i]);
    onOut.add(settings::cfg.onMa[i]);
  }
  out["timeout_s"] = settings::cfg.timeoutS;
  sendJson(out);
}

void handleCalibrate() {
  JsonDocument doc;
  if (deserializeJson(doc, server.arg("plain"))) {
    sendError(400, "ungueltiges JSON");
    return;
  }

  const int id = doc["socket"] | 0;
  if (id < 1 || id > SOCKET_COUNT) {
    sendError(400, "socket muss 1..3 sein");
    return;
  }

  float amps = doc["amps"] | 0.0f;
  const float watts = doc["watts"] | 0.0f;
  if (amps <= 0.05f && watts > 1.0f) amps = watts / static_cast<float>(MAINS_VOLTAGE);
  if (amps <= 0.05f) {
    sendError(400, "amps oder watts angeben");
    return;
  }

  if (!powermeter::calibrate(id - 1, amps)) {
    sendError(422, "Kalibrierung unplausibel - Last eingeschaltet? Messbereich ok?");
    return;
  }

  settings::cfg.countsPerAmp[id - 1] = powermeter::countsPerAmp(id - 1);
  settings::save();

  JsonDocument out;
  out["ok"] = true;
  out["socket"] = id;
  out["counts_per_amp"] = round1(powermeter::countsPerAmp(id - 1) * 100.0f) / 100.0f;
  out["measured_ma"] = round1(powermeter::amps(id - 1) * 1000.0f);
  sendJson(out);
}

void handleScan() {
  const int found = WiFi.scanNetworks();
  JsonDocument doc;
  JsonArray list = doc["networks"].to<JsonArray>();
  for (int i = 0; i < found && i < 20; i++) {
    JsonObject entry = list.add<JsonObject>();
    entry["ssid"] = WiFi.SSID(i);
    entry["rssi"] = WiFi.RSSI(i);
    entry["enc"] = (WiFi.encryptionType(i) != ENC_TYPE_NONE);
  }
  WiFi.scanDelete();
  doc["count"] = found;
  sendJson(doc);
}

void handleWifi() {
  JsonDocument doc;
  if (deserializeJson(doc, server.arg("plain"))) {
    sendError(400, "ungueltiges JSON");
    return;
  }

  const String ssid = doc["ssid"] | "";
  const String pass = doc["pass"] | "";
  if (ssid.length() == 0 || ssid.length() > 32) {
    sendError(400, "ssid fehlt oder zu lang");
    return;
  }
  if (pass.length() > 64) {
    sendError(400, "passwort zu lang");
    return;
  }

  strlcpy(settings::cfg.ssid, ssid.c_str(), sizeof(settings::cfg.ssid));
  strlcpy(settings::cfg.pass, pass.c_str(), sizeof(settings::cfg.pass));
  settings::save();

  JsonDocument out;
  out["ok"] = true;
  out["ssid"] = settings::cfg.ssid;
  out["message"] = "gespeichert - Geraet startet neu";
  sendJson(out);

  wificonfig::rebootSoon(1500);
}

void handleReset() {
  settings::clearNetwork();

  JsonDocument out;
  out["ok"] = true;
  out["message"] =
      "WLAN-Zugangsdaten und API-Token geloescht - neuer Token nach Neustart";
  sendJson(out);

  wificonfig::rebootSoon(1500);
}

void handleNotFound() {
  // Im Setup-Modus alles auf die Startseite umleiten (Captive Portal)
  if (wificonfig::mode() == wificonfig::Mode::SETUP) {
    server.sendHeader("Location", String("http://") + WiFi.softAPIP().toString() + "/", true);
    server.send(302, "text/plain", "");
    return;
  }
  server.send(404, "text/plain", "nicht gefunden");
}

}  // namespace

void begin() {
  // Wichtig: eigene Header muessen angemeldet werden, sonst liefert
  // server.header("X-Token") immer einen leeren String.
  static const char* headerKeys[] = {"X-Token"};
  server.collectHeaders(headerKeys, sizeof(headerKeys) / sizeof(headerKeys[0]));

  server.on("/", HTTP_GET, handleRoot);
  server.on("/api/info", HTTP_GET, handleInfo);     // ohne Token (nur Basisinfo)
  server.on("/api/pair", HTTP_GET, handlePair);     // ohne Token, nur im Setup-AP
  addProtected("/api/status", HTTP_GET, handleStatus);
  addProtected("/api/socket/1", HTTP_POST, []() { handleSocket(0); });
  addProtected("/api/socket/2", HTTP_POST, []() { handleSocket(1); });
  addProtected("/api/socket/3", HTTP_POST, []() { handleSocket(2); });
  addProtected("/api/config", HTTP_POST, handleConfig);
  addProtected("/api/calibrate", HTTP_POST, handleCalibrate);
  addProtected("/api/scan", HTTP_GET, handleScan);
  addProtected("/api/wifi", HTTP_POST, handleWifi);
  addProtected("/api/reset", HTTP_POST, handleReset);
  server.onNotFound(handleNotFound);
  server.begin();
  Serial.printf("[api] Webserver auf Port 80, IP %s\n", wificonfig::ip().c_str());
}

void task() {
  server.handleClient();
  wificonfig::task();
}

void startPairing(uint32_t durationMs) {
  pairingUntil = millis() + durationMs;
  Serial.printf("[pair] Pairing-Fenster offen fuer %lu s\n",
                static_cast<unsigned long>(durationMs / 1000UL));
}

bool pairingActive() {
  if (pairingUntil == 0) return false;
  if (static_cast<int32_t>(millis() - pairingUntil) >= 0) {
    pairingUntil = 0;
    Serial.println("[pair] Pairing-Fenster geschlossen");
    return false;
  }
  return true;
}

}  // namespace api
