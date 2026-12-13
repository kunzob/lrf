# 261214 timing fix: clock-domain crossing helpers (src/cdc_sync.vhd).
# Reset synchronizers: assertion is asynchronous by design. Only the paths
# into their own clear pins are cut; their release to the domain is timed.
set_false_path -to [get_pins -compatibility_mode {*|rst_sync:*|rst_s[*]|clrn}]
# Bit synchronizers: only the first stage samples another clock domain.
set_false_path -to [get_registers {*|sync_bit:*|meta}]
