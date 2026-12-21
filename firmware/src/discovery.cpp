#include "discovery.h"

#include <ArduinoJson.h>
#include <WiFiUdp.h>

#include "config.h"
#include "wificonfig.h"

namespace discovery {

namespace {
WiFiUDP udp;
constexpr char MAGIC[] = "NOSTANDBY?";
uint32_t answered = 0;
}  // namespace

void begin() {
  if (udp.begin(DISCOVERY_PORT)) {
    Serial.printf("[disc] UDP-Discovery auf Port %u\n", DISCOVERY_PORT);
  }
}

void task() {
  const int size = udp.parsePacket();
  if (size <= 0) return;

  char buffer[24];
  const int len = udp.read(buffer, sizeof(buffer) - 1);
  if (len <= 0) return;
  buffer[len] = '\0';

  if (strncmp(buffer, MAGIC, strlen(MAGIC)) != 0) return;

  JsonDocument doc;
  doc["device"] = "nostandby";
  doc["fw"] = FW_VERSION;
  doc["host"] = HOSTNAME;
  doc["ip"] = wificonfig::ip();
  doc["mode"] = (wificonfig::mode() == wificonfig::Mode::SETUP) ? "setup" : "sta";

  String out;
  serializeJson(doc, out);

  udp.beginPacket(udp.remoteIP(), udp.remotePort());
  udp.write(reinterpret_cast<const uint8_t*>(out.c_str()), out.length());
  udp.endPacket();

  answered++;
  if (answered <= 3) {
    Serial.printf("[disc] Antwort an %s (%s)\n",
                  udp.remoteIP().toString().c_str(), out.c_str());
  }
}

}  // namespace discovery
