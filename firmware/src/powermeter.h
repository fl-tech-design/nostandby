#pragma once
// Strommessung über drei ACS712 am CD74HC4051 -> A0
//
// Verfahren: pro Kanal werden SAMPLES_PER_CHANNEL Werte über ~2 Netz-
// perioden gelesen. Aus der Abweichung zum kalibrierten Nullpunkt wird
// der Effektivwert (RMS) gebildet -> funktioniert für Wechsel- und
// Gleichstromlasten. Der Nullpunkt wird bei ausgeschaltetem Relais
// langsam nachgeführt (Temperaturdrift des ACS712).
#include <Arduino.h>
#include "config.h"

namespace powermeter {

void begin();

// Misst alle drei Kanäle (blockiert ca. 3 x 45 ms)
void task();

float amps(uint8_t idx);
float watts(uint8_t idx);
float rmsCounts(uint8_t idx);
uint16_t offset(uint8_t idx);
uint16_t meanRaw(uint8_t idx);

// true, wenn der ADC am Anschlag war (Last > Messbereich)
bool saturated(uint8_t idx);

void setOffset(uint8_t idx, uint16_t value);
void setCountsPerAmp(uint8_t idx, float value);
float countsPerAmp(uint8_t idx);

// Kalibrierung mit bekannter Referenzlast; false bei unplausiblen Werten
bool calibrate(uint8_t idx, float referenceAmps);

// Nullpunkt nachführen – nur aufrufen, wenn das Relais aus ist
void trackOffset(uint8_t idx);

}  // namespace powermeter
