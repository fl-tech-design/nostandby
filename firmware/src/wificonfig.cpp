#include "wificonfig.h"

#include <DNSServer.h>
#include <ESP8266WiFi.h>
#include <ESP8266mDNS.h>

#include "config.h"
#include "settings.h"

namespace wificonfig {

namespace {
DNSServer dnsServer;
Mode currentMode = Mode::SETUP;
uint32_t lastReconnectTry = 0;
uint32_t rebootAt = 0;
bool rebootPending = false;

void startSta() {
  WiFi.persistent(false);
  WiFi.mode(WIFI_STA);
  WiFi.hostname(HOSTNAME);
  WiFi.setAutoReconnect(true);
  WiFi.begin(settings::cfg.ssid, settings::cfg.pass);

  // Verbindungsaufbau mit Timeout – niemals endlos blockieren
  const uint32_t started = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - started < STA_CONNECT_TIMEOUT_MS) {
    delay(250);
  }

  if (WiFi.status() == WL_CONNECTED) {
    currentMode = Mode::STA;
    Serial.printf("[wlan] verbunden mit \"%s\", IP %s\n", settings::cfg.ssid,
                  WiFi.localIP().toString().c_str());

    // mDNS: erreichbar unter http://nostandby.local
    if (MDNS.begin(HOSTNAME)) {
      MDNS.addService("nostandby", "tcp", 80);
      Serial.printf("[mdns] http://%s.local\n", HOSTNAME);
    }
  } else {
    Serial.printf("[wlan] \"%s\" nicht erreichbar -> Setup-Modus\n", settings::cfg.ssid);
    startSetup();
  }
}
}  // namespace

void startSetup() {
  stopSetup();
  WiFi.persistent(false);
  WiFi.mode(WIFI_AP);
  WiFi.softAP(AP_SSID, AP_PASS, AP_CHANNEL);
  delay(200);
  dnsServer.start(53, "*", WiFi.softAPIP());
  currentMode = Mode::SETUP;
  Serial.printf("[wlan] Setup-AP \"%s\" aktiv, IP %s\n", AP_SSID,
                WiFi.softAPIP().toString().c_str());
}

void stopSetup() {
  dnsServer.stop();
}

void begin() {
  if (settings::cfg.ssid[0] == '\0') {
    Serial.println("[wlan] keine Zugangsdaten gespeichert");
    startSetup();
  } else {
    startSta();
  }
}

void task() {
  MDNS.update();

  if (rebootPending && static_cast<int32_t>(millis() - rebootAt) >= 0) {
    Serial.println("[sys] Neustart ...");
    ESP.restart();
  }

  if (currentMode == Mode::SETUP) {
    dnsServer.processNextRequest();
    return;
  }

  if (WiFi.status() != WL_CONNECTED) {
    // Reconnect versuchen, aber gedrosselt (nicht blockierend)
    if (millis() - lastReconnectTry > 15000) {
      lastReconnectTry = millis();
      Serial.println("[wlan] Verbindung verloren, versuche erneut");
      WiFi.reconnect();
    }
  }
}

Mode mode() { return currentMode; }

bool connected() { return WiFi.status() == WL_CONNECTED; }

String ip() {
  return (currentMode == Mode::SETUP) ? WiFi.softAPIP().toString() : WiFi.localIP().toString();
}

int32_t rssi() { return (currentMode == Mode::STA) ? WiFi.RSSI() : 0; }

void rebootSoon(uint32_t delayMs) {
  rebootAt = millis() + delayMs;
  rebootPending = true;
}

}  // namespace wificonfig
