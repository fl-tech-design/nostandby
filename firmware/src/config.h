#pragma once
// =====================================================================
//  Zentrale Konfiguration – NoStandby
//  Alle Hardware-Zuordnungen stammen aus der alten Firmware
//  (legacy/firmware_old/Wemos_D1_Main.ino.ino) und werden mit den
//  Bring-up-Sketches am echten Gerät verifiziert.
// =====================================================================
#include <Arduino.h>

// ---------------- Hardware: CD74HC4051 (Analog-Multiplexer) ----------
// S0/S1/S2 an D1/D2/D3, E (Inhibit) fest auf GND, Ausgang an A0.
constexpr uint8_t PIN_MUX_S[3] = {5, 4, 0};   // GPIO5=D1, GPIO4=D2, GPIO0=D3
constexpr uint8_t PIN_ADC = A0;
constexpr uint16_t MUX_SETTLE_US = 200;       // Einschwingzeit nach Kanalwechsel

// Mux-Kanal -> Bedeutung (per muxscan am 21.12.2026 verifiziert)
// Kanal 5 liefert nur ~7 Counts -> dort haengt KEIN Sensor (die alte
// Firmware las "Sensor 2" auf Kanal 5 und bekam immer 0).
constexpr uint8_t MUX_CH_BUTTON[4] = {2, 3, 1, 0};  // Taster 1..4
constexpr uint8_t MUX_CH_SENSOR[3] = {4, 6, 7};     // ACS712, Reihenfolge per sensormap pruefen

// ---------------- Hardware: Relais (active LOW) ----------------------
constexpr uint8_t PIN_RELAY[3] = {12, 13, 15};  // D6, D7, D8
constexpr bool RELAY_ACTIVE_LOW = true;
constexpr uint16_t RELAY_STAGGER_MS = 150;      // Versatz zwischen Schaltvorgängen
constexpr uint16_t RELAY_MIN_GAP_MS = 1000;     // Mindestpause je Relais

// ---------------- Hardware: LED (D0, invertiert) ---------------------
constexpr uint8_t PIN_LED = 16;
constexpr bool LED_ACTIVE_LOW = true;

// ---------------- Taster --------------------------------------------
constexpr uint16_t BUTTON_ADC_THRESHOLD = 512;  // > 512 = gedrückt
constexpr uint8_t BUTTON_DEBOUNCE_COUNT = 2;    // gleiche Messungen in Folge
constexpr uint32_t BUTTON_HOLD_MS = 5000;       // 5 s halten = schalten

// ---------------- Steckdosen / Messung -------------------------------
constexpr uint8_t SOCKET_COUNT = 3;
constexpr uint16_t MAINS_VOLTAGE = 230;         // für W-Schätzung (cos φ ≈ 1)

// ACS712 an 5 V, Ausgang direkt auf Mux/A0.
// ACHTUNG: Der Typ (5 A / 20 A / 30 A) ist NICHT verifiziert!
//   Aufdruck pruefen: ACS712ELCTR-05B (185 mV/A) / -20A (100 mV/A) / -30A (66 mV/A)
//   Oder aus der Kalibrierung ablesen (countsPerAmp):
//     59 counts/A -> 5-A-Typ, 32 counts/A -> 20-A-Typ, 21 counts/A -> 30-A-Typ
// Annahme bis zur Messung: 20 A (100 mV/A), Offset ~852 Counts
constexpr uint16_t DEFAULT_ADC_OFFSET = 852;
constexpr float DEFAULT_COUNTS_PER_AMP = 31.97f;  // 100 mV/A / 3,128 mV je Count

// Messfenster: 48 Samples à 900 µs ≈ 43 ms ≈ 2 Netzperioden bei 50 Hz
constexpr uint8_t SAMPLES_PER_CHANNEL = 48;
constexpr uint16_t SAMPLE_INTERVAL_US = 900;
constexpr uint16_t ADC_MAX_VALUE = 1023;
constexpr uint16_t ADC_SATURATION_LIMIT = 1020;   // darüber: Messbereich Ende

// ---------------- Standby-Automatik ---------------------------------
constexpr uint16_t DEFAULT_STANDBY_MA = 25;   // darunter: Standby (≈ 5,7 W)
constexpr uint16_t DEFAULT_ON_MA = 60;        // darüber: Gerät läuft (≈ 13,8 W)
constexpr uint32_t DEFAULT_TIMEOUT_S = 120;   // 2 Minuten Standby -> Relais aus
constexpr uint32_t PROBE_MS = 10000;          // Blindfenster nach dem Einschalten
constexpr float OFFSET_TRACK_ALPHA = 0.002f;  // Nachführung des Nullpunkts

// ---------------- Netzwerk / Provisioning ---------------------------
constexpr char AP_SSID[] = "NoStandby-Setup";
constexpr char AP_PASS[] = "nostandby";        // Captive-Portal-Passwort
constexpr uint8_t AP_CHANNEL = 6;
constexpr uint32_t STA_CONNECT_TIMEOUT_MS = 20000;
constexpr char HOSTNAME[] = "nostandby";
constexpr char CONFIG_PATH[] = "/config.json";
constexpr char FW_VERSION[] = "0.1.3";
constexpr uint16_t DISCOVERY_PORT = 4210;   // UDP-Broadcast "NOSTANDBY?"
constexpr uint32_t PAIRING_MS = 60000;      // Pairing-Fenster (Taster 4, 5 s)
constexpr uint32_t RESET_HOLD_MS = 12000;   // WLAN-Reset (Taster 4, 12 s)
