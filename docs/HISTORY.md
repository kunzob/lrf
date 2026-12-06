# History before Git (C:\rpb\tdc_diagnosis, read-only archive)

Until 2026-12-07 every change was a full copy of the Quartus project. The archive stays untouched; this page maps where each piece of work lives.

| Line | Location | Content | Status |
|---|---|---|---|
| Release line | `261203_lrf_fw_base` → `experiments\261204_PHLUX_5_5F78_6032` | Console firmware, Phlux; build 1 (0x5F78, SOF 56b8983d…), **build 2 = v1.0.0** (bins 21, JIC 70284b4e…), build 3 (+LAS telemetry, JIC 28b743b8…) | v1.0.0 in Git |
| LRF protocol + modes | `261203_lrf_fw_base` (edited in place 2026-12-07, originals in `software\rpb\_backup_261207`) | `>LM` protocol, Mt/Md/Mf/Op, Standby/Off; SOF in that folder does NOT contain it | to `feature/lrf-protocol` |
| Feature line | `261129_*` → `261130_*` → `261201_PHLUX_BOOTING_NOM_TXMRXM_ONOFF` → `261203_BOOTING_NOM_BIAS_ON_OFF` | IBIT/PBIT, auto start-up, multi-group LAS, receiver profiles, VHDL group status + LT3482 gating | to `feature/booting-port` |
| P00C1 / 5F78 line | `evidence\phlux_bin_min_bias_20261202` and related | HSC / Bin / Min / BIAS commands, one-peak output | not merged; review later |
| Excelitas 4 diagnosis | `experiments\261204_Excelitas_4_*`, `261204_Excelitas4_SPI_*`, report `261203_lrf_fw_base_old\Report\Excelitas4_failed_report.md` | BME280 ID 0xE0 vs 0x60 | open issue |
| UART0 115200 count-loss diagnosis | `baseline_57600`, `candidate_115200`, `failing_115200*`, `evidence\INDEX.txt` | TDC count investigation | archive |

STM32L011 power-controller firmware (with the 2026-12-07 PWR_SAFE race fix) is on the other PC: `...\LRF_Project\01_RPB\03_Firmware_MCU\STM32L011_WakeOnUART01` – to be added under `mcu/`.
