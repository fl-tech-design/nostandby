#include "standby.h"

#include "buttons.h"
#include "powermeter.h"
#include "relays.h"
#include "settings.h"

namespace standby {

namespace {
struct SocketState {
  State state;
  uint32_t stateSince;
  uint32_t standbySince;
  const char* reason;
};

SocketState sockets[SOCKET_COUNT];

const char* nameOf(State state) {
  switch (state) {
    case State::PROBE: return "probe";
    case State::ON: return "on";
    case State::TIMER: return "timer";
    case State::OFF:
    default: return "off";
  }
}

uint32_t timeoutMs() {
  return settings::cfg.timeoutS * 1000UL;
}

void enter(uint8_t idx, State state, const char* reason) {
  sockets[idx].state = state;
  sockets[idx].stateSince = millis();
  sockets[idx].reason = reason;
}

void handleButton(uint8_t idx) {
  if (!buttons::holdEvent(idx)) return;

  if (sockets[idx].state == State::OFF) {
    enter(idx, State::PROBE, "button_on");
    relays::request(idx, true);
  } else {
    enter(idx, State::OFF, "button_off");
    relays::request(idx, false);
  }
}

void handleState(uint8_t idx, float milliamps, uint32_t now) {
  switch (sockets[idx].state) {
    case State::OFF:
      relays::request(idx, false);
      // Nullpunkt nur nachführen, wenn wirklich kein Strom fließen kann
      if (!relays::actual(idx)) powermeter::trackOffset(idx);
      break;

    case State::PROBE:
      relays::request(idx, true);
      if (now - sockets[idx].stateSince >= PROBE_MS) {
        enter(idx, State::ON, "running");
      }
      break;

    case State::ON:
      relays::request(idx, true);
      if (milliamps < settings::cfg.standbyMa[idx]) {
        sockets[idx].state = State::TIMER;
        sockets[idx].standbySince = now;
        sockets[idx].reason = "standby_detected";
      }
      break;

    case State::TIMER:
      relays::request(idx, true);
      if (milliamps > settings::cfg.onMa[idx]) {
        enter(idx, State::ON, "running");           // Hysterese: Gerät läuft wieder
      } else if (milliamps < settings::cfg.standbyMa[idx] &&
                 (now - sockets[idx].standbySince) >= timeoutMs()) {
        enter(idx, State::OFF, "standby_timeout");  // Relais wird abgeschaltet
        relays::request(idx, false);
      }
      break;
  }
}
}  // namespace

void begin() {
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    sockets[i].state = State::OFF;
    sockets[i].stateSince = millis();
    sockets[i].standbySince = 0;
    sockets[i].reason = "boot";
    relays::request(i, false);
  }
}

void task() {
  const uint32_t now = millis();
  for (uint8_t i = 0; i < SOCKET_COUNT; i++) {
    handleButton(i);
    handleState(i, powermeter::amps(i) * 1000.0f, now);
  }
}

void setManual(uint8_t idx, bool on, const char* reason) {
  if (idx >= SOCKET_COUNT) return;
  enter(idx, on ? State::PROBE : State::OFF, reason);
  relays::request(idx, on);
}

Info info(uint8_t idx) {
  Info out = {State::OFF, "off", "unknown", 0};
  if (idx >= SOCKET_COUNT) return out;

  out.state = sockets[idx].state;
  out.stateName = nameOf(sockets[idx].state);
  out.reason = sockets[idx].reason;

  if (sockets[idx].state == State::TIMER) {
    const uint32_t elapsed = millis() - sockets[idx].standbySince;
    const uint32_t total = timeoutMs();
    out.secondsLeft = (elapsed < total) ? (total - elapsed) / 1000UL : 0;
  }
  return out;
}

bool wantsPower(uint8_t idx) {
  if (idx >= SOCKET_COUNT) return false;
  return sockets[idx].state != State::OFF;
}

}  // namespace standby
