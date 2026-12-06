# Acquisition clocks derived from bnd_test_block.vhd:342-372.
# No false paths, multicycle paths, asynchronous clock groups or I/O-delay guesses.
create_clock -name OSC50 -period 20.000 [get_ports {OSC_CLK_50M_PI}]
derive_pll_clocks

# The retained acquisition PLL has one output in the current design.
set acq_pll_clocks [get_clocks {*PLL_OUTPUT_COUNTER*}]
if {[get_collection_size $acq_pll_clocks] != 1} {
    error "Acquisition clock constraints: expected exactly one retained PLL output; inspect changed design"
}
foreach_in_collection acq_pll_clock $acq_pll_clocks {
    set acq_pll_target [get_clock_info $acq_pll_clock -targets]
}
set acq_p0 [get_registers {BND_TEST_block:BND_TEST_block_a|pll_37_5m_p0_clk}]
set acq_p90 [get_registers {BND_TEST_block:BND_TEST_block_a|pll_37_5m_p90_clk}]
if {[get_collection_size $acq_p0] != 1 || [get_collection_size $acq_p90] != 1} {
    error "Acquisition clock constraints: divider register missing or ambiguous"
}
# P0 toggles at each 75MHz rising edge. P90 copies P0 on the falling edge.
create_generated_clock -name P0 -source $acq_pll_target -divide_by 2 $acq_p0
create_generated_clock -name P90 -source $acq_pll_target -edges {2 4 6} $acq_p90
# Inversions and the phase-selection mux propagate the appropriate clocks.
# Do not declare the phase clocks asynchronous; they are derived together.
derive_clock_uncertainty
