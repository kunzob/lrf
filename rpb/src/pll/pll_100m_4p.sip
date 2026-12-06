set_global_assignment -entity "pll_100m_4p" -library "lib_pll_100m_4p" -name IP_TOOL_NAME "altera_pll"
set_global_assignment -entity "pll_100m_4p" -library "lib_pll_100m_4p" -name IP_TOOL_VERSION "18.1"
set_global_assignment -entity "pll_100m_4p" -library "lib_pll_100m_4p" -name IP_TOOL_ENV "mwpim"
set_global_assignment -library "lib_pll_100m_4p" -name SPD_FILE [file join $::quartus(sip_path) "pll_100m_4p.spd"]

set_global_assignment -library "lib_pll_100m_4p" -name MISC_FILE [file join $::quartus(sip_path) "pll_100m_4p_sim/pll_100m_4p.vho"]
