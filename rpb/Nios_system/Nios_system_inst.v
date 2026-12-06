	Nios_system u0 (
		.NP_0_avalon_slave1_address      (<connected-to-NP_0_avalon_slave1_address>),      //         NP_0_avalon_slave1.address
		.NP_0_avalon_slave1_readdata     (<connected-to-NP_0_avalon_slave1_readdata>),     //                           .readdata
		.NP_0_avalon_slave1_writedata    (<connected-to-NP_0_avalon_slave1_writedata>),    //                           .writedata
		.NP_0_avalon_slave1_chipselect_n (<connected-to-NP_0_avalon_slave1_chipselect_n>), //                           .chipselect_n
		.NP_0_avalon_slave1_read_n       (<connected-to-NP_0_avalon_slave1_read_n>),       //                           .read_n
		.NP_0_avalon_slave1_write_n      (<connected-to-NP_0_avalon_slave1_write_n>),      //                           .write_n
		.NP_0_reset_sink1_reset_n        (<connected-to-NP_0_reset_sink1_reset_n>),        //           NP_0_reset_sink1.reset_n
		.clk_0                           (<connected-to-clk_0>),                           //               clk_0_clk_in.clk
		.reset_n                         (<connected-to-reset_n>),                         //         clk_0_clk_in_reset.reset_n
		.rxd_to_the_uart_0               (<connected-to-rxd_to_the_uart_0>),               // uart_0_external_connection.rxd
		.txd_from_the_uart_0             (<connected-to-txd_from_the_uart_0>),              //                           .txd
		.rxd_to_the_uart_1               (<connected-to-rxd_to_the_uart_1>),               // uart_0_external_connection.rxd
		.txd_from_the_uart_1             (<connected-to-txd_from_the_uart_1>)              //                           .txd
	);

