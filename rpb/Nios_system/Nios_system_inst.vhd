	component Nios_system is
		port (
			NP_0_avalon_slave1_address      : out std_logic_vector(15 downto 0);                    -- address
			NP_0_avalon_slave1_readdata     : in  std_logic_vector(31 downto 0) := (others => 'X'); -- readdata
			NP_0_avalon_slave1_writedata    : out std_logic_vector(31 downto 0);                    -- writedata
			NP_0_avalon_slave1_chipselect_n : out std_logic;                                        -- chipselect_n
			NP_0_avalon_slave1_read_n       : out std_logic;                                        -- read_n
			NP_0_avalon_slave1_write_n      : out std_logic;                                        -- write_n
			NP_0_reset_sink1_reset_n        : out std_logic;                                        -- reset_n
			clk_0                           : in  std_logic                     := 'X';             -- clk
			reset_n                         : in  std_logic                     := 'X';             -- reset_n
			rxd_to_the_uart_0               : in  std_logic                     := 'X';             -- rxd
			txd_from_the_uart_0             : out std_logic;                                         -- txd
			rxd_to_the_uart_1               : in  std_logic                     := 'X';             -- rxd
			txd_from_the_uart_1             : out std_logic                                         -- txd
		);
	end component Nios_system;

	u0 : component Nios_system
		port map (
			NP_0_avalon_slave1_address      => CONNECTED_TO_NP_0_avalon_slave1_address,      --         NP_0_avalon_slave1.address
			NP_0_avalon_slave1_readdata     => CONNECTED_TO_NP_0_avalon_slave1_readdata,     --                           .readdata
			NP_0_avalon_slave1_writedata    => CONNECTED_TO_NP_0_avalon_slave1_writedata,    --                           .writedata
			NP_0_avalon_slave1_chipselect_n => CONNECTED_TO_NP_0_avalon_slave1_chipselect_n, --                           .chipselect_n
			NP_0_avalon_slave1_read_n       => CONNECTED_TO_NP_0_avalon_slave1_read_n,       --                           .read_n
			NP_0_avalon_slave1_write_n      => CONNECTED_TO_NP_0_avalon_slave1_write_n,      --                           .write_n
			NP_0_reset_sink1_reset_n        => CONNECTED_TO_NP_0_reset_sink1_reset_n,        --           NP_0_reset_sink1.reset_n
			clk_0                           => CONNECTED_TO_clk_0,                           --               clk_0_clk_in.clk
			reset_n                         => CONNECTED_TO_reset_n,                         --         clk_0_clk_in_reset.reset_n
			rxd_to_the_uart_0               => CONNECTED_TO_rxd_to_the_uart_0,               -- uart_0_external_connection.rxd
			txd_from_the_uart_0             => CONNECTED_TO_txd_from_the_uart_0,              --                           .txd
			rxd_to_the_uart_1               => CONNECTED_TO_rxd_to_the_uart_1,               -- uart_0_external_connection.rxd
			txd_from_the_uart_1             => CONNECTED_TO_txd_from_the_uart_1              --                           .txd
		);

