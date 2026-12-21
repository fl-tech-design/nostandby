#pragma once
// Standby-Automatik: erkennt Dauerstandby und trennt die Steckdose
//
//   OFF ──(Taste 5 s / App)──► PROBE (10 s Blindfenster, Einschaltstrom)
//                                 └──► ON ──(I < standbyMa)──► TIMER
//                                        ▲                        │
//                                        └──(I > onMa)────────────┤
//                                                                 │ (timeoutS)
//                                          OFF ◄──────────────────┘
#include <Arduino.h>
#include "config.h"

namespace standby {

enum class State : uint8_t { OFF, PROBE, ON, TIMER };

struct Info {
  State state;
  const char* stateName;   // "off" | "probe" | "on" | "timer"
  const char* reason;      // Grund des letzten Wechsels
  uint32_t secondsLeft;    // Restzeit im TIMER (0 = kein Timer aktiv)
};

void begin();

// Zyklisch aufrufen (nach powermeter::task())
void task();

// Manuelles Schalten (App / Test)
void setManual(uint8_t idx, bool on, const char* reason);

Info info(uint8_t idx);

// Soll das Relais dieser Steckdose eingeschaltet sein?
bool wantsPower(uint8_t idx);

}  // namespace standby
