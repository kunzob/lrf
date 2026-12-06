set_global_assignment -entity "pll_75m_2p" -library "lib_pll_75m_2p" -name IP_TOOL_NAME "altera_pll"
set_global_assignment -entity "pll_75m_2p" -library "lib_pll_75m_2p" -name IP_TOOL_VERSION "18.1"
set_global_assignment -entity "pll_75m_2p" -library "lib_pll_75m_2p" -name IP_TOOL_ENV "mwpim"
set_global_assignment -library "lib_pll_75m_2p" -name SPD_FILE [file join $::quartus(sip_path) "pll_75m_2p.spd"]

set_global_assignment -library "lib_pll_75m_2p" -name MISC_FILE [file join $::quartus(sip_path) "pll_75m_2p_sim/pll_75m_2p.vho"]
