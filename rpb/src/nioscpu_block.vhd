
--=========================================================
--	Top of NIOS CPU
--=========================================================
library ieee ;
use ieee.std_logic_1164.all ;
use ieee.std_logic_arith.all ;
use ieee.std_logic_unsigned.all ;
use work.pkg_rpb.all;

entity nioscpu_block is
port(
	NIOSCPU_GO	: out	NIOSCPU_form ;
	CLK_GI		: in	CLK_form ;
	NIOSREG_GI	: in	NIOSREG_form ;
	TOPSIG_GI	: in	TOPSIG_form ;
	RSTn_I		: in	std_logic := '1'	-- 261209 FPGA logic reset (bd_rst_n)
);
end nioscpu_block ;

architecture behave of nioscpu_block is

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
	
	
	signal addr_v		: std_logic_vector(15 downto 0) ;
	signal cs_n			: std_logic ;
	signal rd_n			: std_logic ;
	signal rstn_o		: std_logic ;
	signal wr_n			: std_logic ;
	signal wr_data_v	: std_logic_vector(31 downto 0) ;
	signal debug_txd	: std_logic ;
	signal debug2_txd	: std_logic ;

begin
	NIOSCPU_GO.addr_v		<=	addr_v ;
	NIOSCPU_GO.cs_n			<=	cs_n ;
	NIOSCPU_GO.rd_n			<=	rd_n ;
	NIOSCPU_GO.wr_n			<=	wr_n ;
	NIOSCPU_GO.wr_data_v	<=	wr_data_v ;
	NIOSCPU_GO.debug_txd	<=	debug_txd ;
	NIOSCPU_GO.debug2_txd	<=	debug2_txd ;
	
	Nios_system_a : component Nios_system
		port map (
			NP_0_avalon_slave1_address      => addr_v,      
			NP_0_avalon_slave1_readdata     => NIOSREG_GI.rd_data_v,     
			NP_0_avalon_slave1_writedata    => wr_data_v,   
			NP_0_avalon_slave1_chipselect_n => cs_n, 
			NP_0_avalon_slave1_read_n       => rd_n,       
			NP_0_avalon_slave1_write_n      => wr_n,     
			NP_0_reset_sink1_reset_n        => rstn_o,       
			clk_0                           => CLK_GI.main,         
			reset_n                         => NIOSREG_GI.bp_rst_n and RSTn_I,  -- 261209 also held in reset until bd_rst_n = 1 (1.5 s)
			rxd_to_the_uart_0               => TOPSIG_GI.debug_rxd,          
			txd_from_the_uart_0             => debug_txd,             
			rxd_to_the_uart_1               => TOPSIG_GI.debug2_rxd,          
			txd_from_the_uart_1             => debug2_txd                       
		);
	
end behave ;

