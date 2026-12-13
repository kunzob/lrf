# 261214 timing fix: clock-domain crossing helpers (src/cdc_sync.vhd).
# Reset synchronizers: assertion is asynchronous by design. Only the paths
# into their own clear pins are cut; their release to the domain is timed.
set_false_path -to [get_pins -compatibility_mode {*|rst_sync:*|rst_s[*]|clrn}]
# Bit synchronizers: only the first stage samples another clock domain.
set_false_path -to [get_registers {*|sync_bit:*|meta}]
# Multi-bit status/settings synchronizers: only the first sample is asynchronous.
set_false_path -to [get_registers {*|status_sync:*|s1[*]}]

# The received laser trigger (pin or test-mode generator) is an asynchronous
# event. These registers are its first samples on each phase clock (the
# 4-phase capture); everything after them stays timed.
set_false_path -to [get_registers {*BND_TEST_block_a|lsr_trg_p0 *BND_TEST_block_a|lsr_trg_p90 *BND_TEST_block_a|lsr_trg_p180 *BND_TEST_block_a|lsr_trg_p270 *BND_TEST_block_a|ramping_st_0 *BND_TEST_block_a|rsv_sht_trg_in_d[0]}]

# Nios read of the 75 MHz histogram RAM (nosreg_block.vhd, combinational
# decode). The NP slave holds address and read for 3 bus clocks (setupTime 1,
# readWaitTime 2) and captures readdata 60 ns after read starts. The RAM needs
# up to 13.3 ns for the next 75 MHz edge plus one more edge for its output
# register (26.7 ns), so 33 ns remain for the two halves: 16 ns each.
set_max_delay 16 -from [get_clocks {OSC50}] -to [get_registers {*dpram_a12d64_accum_nios*}]
set_max_delay 16 -from [get_registers {*dpram_a12d64_accum_nios*}] -to [get_registers {*av_readdata_pre[*]}]
