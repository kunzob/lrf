# LRF firmware (RPB)

Firmware for the LRF system (RPB controller with Cyclone V SX FPGA + Nios II, TXM, RXM), built to behave like the LRF 6019 (Integrator Manual, Version C).

| Folder | Content |
|---|---|
| `rpb/` | Quartus Prime 18.1 project (`rpb.qpf`, revision `rpb_top`) with the Nios II application `rpb/software/rpb` and BSP `rpb/software/rpb_bsp` |
| `mcu/` | STM32L011 power controller firmware (to be added) |
| `docs/` | Release process, deliveries log, history of the development lines |
| `CHANGELOG.md` | What changed in each version |

Generated files (`db/`, `output_files/`, `obj/`, SOF/JIC) are not in Git. Every delivered image is archived, read-only, in `C:\rpb\releases\<version>_<yymmdd>\` with its hashes, logs and fitted database.

## Build (Nios II Command Shell)

```
cd rpb/software/rpb && make all mem_init_generate
cp mem_init/onchip_memory2_0.hex ../../onchip_memory2_0.hex
cd ../.. && quartus_cdb rpb -c rpb_top --update_mif && quartus_asm rpb -c rpb_top
quartus_cpf -c <release>.cof
```

A software-only release reuses the fitted database. A change to `rpb/src` (VHDL) or the Qsys system needs a full Quartus compile and its own timing check.

## Rules

See `docs/RELEASE_PROCESS.md`. In short: `main` holds only verified firmware, each feature is developed on its own branch, every delivery is a tag plus a frozen release folder, and every delivery is recorded in `docs/DELIVERIES.md`.
