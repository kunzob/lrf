# Only first stages of single-bit completion handshakes are asynchronous.
# Sequence-end is sticky; transfer-active lasts ~100us; done is sticky.
# Second stages, drain logic and CPU completion must meet normal timing.
set_false_path -to [get_registers {*completion_guard*|end_meta *completion_guard*|active_meta *completion_guard*|done_meta *completion_guard*|legacy_meta}]
# Reset asserts asynchronously; ram_reset_meta -> ram_reset_sync releases on RAM clocks.
# Only raw assertion/deassertion into that reset synchronizer is asynchronous.
# The inter-stage data path and ram_reset_sync -> state recovery/removal stay timed.
set_false_path -from [get_registers {*|test_start_reg_v}] -to [get_registers {*completion_guard*|ram_reset_meta *completion_guard*|ram_reset_sync}]
# 261214: the block reset asserts the same synchronizer asynchronously; cut only its clear pins.
set_false_path -to [get_pins -compatibility_mode {*completion_guard*|ram_reset_meta|clrn *completion_guard*|ram_reset_sync|clrn}]
