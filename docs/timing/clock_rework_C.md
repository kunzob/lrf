# Clock rework (C): decision and plan, 14 Dec 2026

## Decision

Replace the four fabric-made 37.5 MHz phase clocks (P0, P90, P180, P270) and the
phase-select clock mux with one sampling clock from the PLL:

- **150 MHz capture clock** (PLL output). The received trigger and the return
  comparator (SND_STOP / MP572) are both sampled on this one clock, every 6.67 ns.
  This is the same 6.67 ns (1 m) bin as today's 4 phases.
- **37.5 MHz processing clock** from the same PLL (divide by 4, phase-locked to
  150 MHz). Four 150 MHz samples are packed into one 4-bit word per 37.5 MHz cycle,
  which is the same 4-lane / 64-bit word the histogram RAM already uses.
- **Trigger alignment is done on data.** The trigger's position inside the word
  (0..3) shifts the return words. This replaces `pll_37_5m_sel` switching the clock.
- The histogram read-modify-write, transfer engine, counters and the later FPGA
  noise filter all run in the single 37.5 MHz domain (75 MHz is kept only where the
  DAC ramp needs it).

## Why (from the code and the STA on 13-14 Dec)

1. **Bin widths are unequal today.** Clock arrival at the four return-sampling
   registers (baseline fit, 0134fbd, slow 100C) gives sample spacings of
   6.31 / 6.86 / 6.62 / 6.88 ns instead of 6.67 ns (fast -40C: 6.49 / 6.88 / 6.67 /
   6.63 ns). A 4-phase TDC with unequal bins puts a fixed 4-bin pattern on the
   noise floor. This is a possible cause of the observed 4-bin phase imbalance; it
   has not been confirmed on the bench.
2. **Start and stop are not sampled at the same instant per phase.** The trigger
   register for phase 270 is clocked 0.43 ns earlier than the return register for
   the same phase (7.93 vs 8.36 ns, slow 100C). The error depends on which phase
   the trigger lands in, so it does not cancel in the distance.
3. Both effects depend on placement and temperature, so they can change from one
   compile to the next. A single PLL clock on a global network has tens of ps of skew.
4. The phase-selected clock is a combinational mux of four ripple clocks and feeds
   about 940 registers. The histogram write (75 MHz) samples `pll_37_5m_sel_clk` as
   data and takes the address from the selected domain. These are the remaining
   -5.3 ns setup paths after fixes A and B. No constraint can make them correct,
   because the margin depends on which phase was selected.
5. The noise filter, when it moves into the FPGA, needs one clean domain with the 4
   lanes side by side. The new structure gives exactly that.

## Effects

- **Distance:** same 1 m bins; per-phase offsets and unequal bin widths removed. The
  fixed pipeline latency changes, so the bin-0 offset (and the laser-leak bins
  21-23 that rx_filter skips) must be measured again on the bench and the software
  constants updated if they move.
- **Power:** the 150 MHz clock reaches about 10 registers (2 inputs, plus a 4-sample
  shift and edge detect). Today, four 37.5 MHz phase clocks drive their own logic,
  and the mux clock alone reaches about 940 registers. Total dynamic power is expected
  to be similar or slightly lower; the PowerPlay estimate is to be compared before and
  after.
- **Timing / build:** all acquisition paths become single-clock or PLL-related.
  The qsf location constraints for the phase registers and the 4-phase SDC go away.
- **Risk:** this is the core sampling path. It needs a ModelSim testbench comparing
  old and new histograms for synthetic trigger/return timings in all four trigger
  phases (same bins up to a constant offset), then a bench check of range offset,
  the 4-bin pattern on noise, and known-distance targets.

## Order

1. Bench-check fixes A and B (commits 8f418ca, 77c0095) on their own.
2. Implement C on fix/timing-constraints: PLL outputs, 150 MHz front-end,
   deserializer and data alignment, single-domain histogram write.
3. Simulation comparison (all four phases), then compile and STA.
4. Bench: range offset, 4-bin pattern on noise, known targets; update the
   software bin constants if the offset moved.
