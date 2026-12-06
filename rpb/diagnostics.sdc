# Only diagnostic synchronizer first stages are asynchronous observation points.
# Acquisition clocks and acquisition path exceptions are unchanged.
set_false_path -to [get_registers {*acquisition_diag*|ctl_s_meta[*] *acquisition_diag*|ctl_r_meta[*] *acquisition_diag*|ack_s_meta[*] *acquisition_diag*|ack_r_meta[*] *acquisition_diag*|ctl_p_meta[*] *acquisition_diag*|ack_p_meta[*]}]
# Frozen source counters remain unchanged after freeze acknowledgement. CPU waits
# two acknowledgement synchronizer stages PLUS four50MHz guard cycles before
# capturing the bus. Bound physical bus delay to60ns (<80ns guard alone).
# Quartus18.1 includes clock-network delays in set_max_delay; use40ns here and
# additionally verify actual data delay<60ns in the fitted report.
set_max_delay 40.0 -from [get_registers {*acquisition_diag*|sc* *acquisition_diag*|rc* *acquisition_diag*|pc* *acquisition_diag*|s_over *acquisition_diag*|r_over *acquisition_diag*|p_over}] -to [get_registers {*acquisition_diag*|snap*}]
