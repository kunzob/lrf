
module Nios_system (
	NP_0_avalon_slave1_address,
	NP_0_avalon_slave1_readdata,
	NP_0_avalon_slave1_writedata,
	NP_0_avalon_slave1_chipselect_n,
	NP_0_avalon_slave1_read_n,
	NP_0_avalon_slave1_write_n,
	NP_0_reset_sink1_reset_n,
	clk_0,
	reset_n,
	rxd_to_the_uart_0,
	txd_from_the_uart_0,
	rxd_to_the_uart_1,
	txd_from_the_uart_1);	

	output	[15:0]	NP_0_avalon_slave1_address;
	input	[31:0]	NP_0_avalon_slave1_readdata;
	output	[31:0]	NP_0_avalon_slave1_writedata;
	output		NP_0_avalon_slave1_chipselect_n;
	output		NP_0_avalon_slave1_read_n;
	output		NP_0_avalon_slave1_write_n;
	output		NP_0_reset_sink1_reset_n;
	input		clk_0;
	input		reset_n;
	input		rxd_to_the_uart_0;
	output		txd_from_the_uart_0;
	input		rxd_to_the_uart_1;
	output		txd_from_the_uart_1;
endmodule
