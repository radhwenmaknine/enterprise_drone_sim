# Realistic UAV Sensor Simulation (`SensorManager`)

## 1. Signal Separation
`True Physical State` → `Hardware Sensor Models` (sampling Hz, Gaussian noise, bias, random-walk drift, range clamping, latency queue, failure modes) → `Measured State` → `Complementary Sensor Fusion` → `Estimated State`.

## 2. Sensor Specifications (Initial Avionics Calibration)
| Sensor | Sampling Hz | Latency | Range / Noise | Failure Modes |
|---|---|---|---|---|
| Accelerometer | 240 Hz | 4 ms | `±16 g`, `0.035 m/s²` | `none`, `dropout`, `frozen`, `bias_spike` |
| Gyroscope | 240 Hz | 4 ms | `±2000 °/s`, `0.0035 rad/s` | `none`, `dropout`, `frozen`, `bias_spike` |
| Magnetometer | 50 Hz | 20 ms | `±180°`, `0.8°` + interference | `none`, `dropout`, `frozen` |
| Barometer | 50 Hz | 40 ms | `-500..9000 m`, `0.04 m` | `none`, `dropout`, `frozen` |
| GPS / RTK | 10 Hz | 120 ms | `0.18 m` (GPS) / `0.03 m` (RTK FIX) | `none`, `dropout`, `frozen` |
