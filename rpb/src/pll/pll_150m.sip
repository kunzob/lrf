set_global_assignment -entity "pll_150m" -library "lib_pll_150m" -name IP_TOOL_NAME "altera_pll"
set_global_assignment -entity "pll_150m" -library "lib_pll_150m" -name IP_TOOL_VERSION "18.1"
set_global_assignment -entity "pll_150m" -library "lib_pll_150m" -name IP_TOOL_ENV "mwpim"
set_global_assignment -library "lib_pll_150m" -name SPD_FILE [file join $::quartus(sip_path) "pll_150m.spd"]

set_global_assignment -library "lib_pll_150m" -name MISC_FILE [file join $::quartus(sip_path) "pll_150m_sim/pll_150m.vho"]
