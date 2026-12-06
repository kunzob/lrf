# Changelog

## [Unreleased]

### Added (feature/version-report)
- `VSN` prints a new last line `FW Version, X.Y.Z (<git hash>, <build date> <time>)`; `-dirty` marks a build from uncommitted changes.
- Firmware version constants `FW_VER_MAJOR/MINOR/PATCH` in `main.H` (now 1.1.0); the existing `Nios Version` line shows the same number (was fixed 0.0.1).
- `tools/build.sh`: one-command software build; output named `LRF_RPB_v<ver>_<yymmdd>_<hash>.sof/.jic`.

### Added (feature/operating-modes)
- `SBM` Standby (TXM/RXM off, FPGA measurement logic in reset), `NOM` Normal, `OFM` Off via `F_SW_SHUTDOWN` -> STM32L011. Replies `MODE:STANDBY` / `MODE:NORMAL` / `MODE:OFF`.
- In Standby only `FLAS` and `NOM` run; every other command (`OFM` and `SBM` included) replies `STANDBY: CMD BLOCKED` (manual: Standby -> Off only by PWR_SAFE). After `OFM` all commands are ignored until power is removed.

### Added (feature/bit)
- `IBIT` / `PBIT` (ported from 261203_BOOTING lrf_bit.c), on command only. Powers TXM/RXM with the 25 °C APD reference, LTC2990 single conversion (70 ms), evaluates, powers off (rails already on are left on). Blocked in Standby.
- Replies `RAM:<bytes tested>` + `IBIT:<hex>`, and `PBIT:<hex>,<hex>`.
- RAM test: 1 KB pattern buffer plus March C- over the free Nios memory (heap end to 1 KB below the stack pointer).
- IBIT bits 3..1 (flash, RFC, EEPROM) are NOT tested and read 1. Real flash test planned.

### Added (feature/fake-range)
- `FLAS` fake range request (manual 6.5.2): no laser, no hardware access, allowed in Standby. Replies `TD:123, TDC:5dc` in the LAS/MAX format.

### Added (feature/pulse-delay)
- `PDL` reads the lasing pulse synch delay from the TXM (request 11 23, reply 11 03 with ASCII ns) and prints `PDL:<value> ns`. Powers TXM/RXM if needed and off again. Not yet used in the range calculation.
- A reply frame 11 23 (shape of our own request) is skipped as an echo. Errors `PDL ERR:1..4`; for 3/4 the raw bytes are printed (`PDL RAW:`).

Planned, each on its own feature branch from v1.0.0:
- `feature/lrf-protocol` – LRF 6019 `>LM` host protocol (AC/NA/`<`/`!`, checksum), `Mt` (0–8), `Md`, `Mf`, Normal/Standby/Off modes, `<` at boot. Source: work of 2026-12-07 in `tdc_diagnosis\261203_lrf_fw_base` (written on the 261203 parent, must be re-applied on v1.0.0).
- `feature/booting-port` – features of `261203_BOOTING_NOM_BIAS_ON_OFF`: IBIT/PBIT, automatic start-up, multi-group LAS, per-group TXM/RXM power, receiver profiles, LT3482 shutdown with the rails.
- Issue: Excelitas 4 TEMP ERR (BME280 ID reads 0xE0, expected 0x60) – unresolved.

## [1.0.0] – 2026-12-04 (delivered)

Image `261204_PHLUX_5_5F78_6032.jic` (SHA-256 70284b4e…). Software update on the fitted FPGA of `261203_lrf_fw_base` (SOF 5ff76a92…).

- Phlux APD reference at 25 °C changed 0x5F9F → 0x5F78 (5.308 DAC counts/°C unchanged).
- MAX/LAS peak scan covers bins 21–14999 inclusive; counts at or below 0xA are ignored (was 0x25).
- Inherited from 261203_lrf_fw_base: INIT/TMP/STT/MAX/LAS console commands, temperature-compensated APD bias, guarded completion poll, UART0/UART1 115200 8N1.

Note: the source of this version was reconstructed from the next build (which only added 3 LAS telemetry lines) and is confirmed by rebuilding to the identical JIC.
