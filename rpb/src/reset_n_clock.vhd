--===============================================
--	Generate the global reset and clocks...
--===============================================
library ieee ;
use ieee.std_logic_1164.all ;
use ieee.std_logic_arith.all ;
use ieee.std_logic_unsigned.all ;
use work.pkg_rpb.all;  

entity Reset_n_clock is
port(
	RSTn_I		: in	std_logic ;
	CLK_50M_I	: in	std_logic ;
	CLOCKS_O	: out	CLK_Form ;
	RSTn_O		: out	std_logic ; -- 261210 ~2 ms '0' (was 1.5 s)
	RSTn_long_O	: out	std_logic   -- 261210 ~21 ms '0' (was 2.5 s)
);
end Reset_n_clock ;

architecture behave of Reset_n_clock is
	signal rst_n		: std_logic ;
	signal reset_cnt	: integer range 0 to 4095 ;
	signal reset_long_cnt	: integer range 0 to 4095 ;
	
	signal clk_hf		: std_logic ; -- 25 MHz
	signal clk_us		: std_logic ; -- 1 MHz
	signal i2c_clk		: std_logic ; -- 125 KHz
	signal clk_ser		: std_logic ; -- 50 KHz
	signal clk_ms		: std_logic ; -- 1 KHz
	signal car_1us		: std_logic ; -- 1 usec pulse

begin
	RSTn_O	<=	rst_n;

	CLOCKS_O.main		<=	CLK_50M_I ; -- 50 MHz
	CLOCKS_O.half		<=	clk_hf ;    -- 25 MHz
	CLOCKS_O.usec		<=	clk_us ;    -- 1 MHz
	CLOCKS_O.i2c_clk	<=	i2c_clk ;   -- 125 KHz
	CLOCKS_O.clk_ser	<=	clk_ser ;   -- 50 KHz
	CLOCKS_O.msec		<=	clk_ms ;    -- 1 KHz
	CLOCKS_O.pulse		<=	clk_ser ;   -- 1 usec pulse

	--	RESET generation...
	process(RSTn_I, clk_ms)
	begin
		if RSTn_I = '0'then
			reset_cnt	<=	0;
			rst_n		<=	'0';
			RSTn_long_O	<=	'0';
		elsif rising_edge(clk_ms) then
			if reset_cnt = 1 then -- 261210 boot speed-up (was 1499 = 1.5 s)
				rst_n		<=	'1';
			else
				rst_n		<=	'0';
				reset_cnt	<=	reset_cnt + 1;
			end if;
			
			if reset_long_cnt = 20 then -- 261210 boot speed-up (was 2499 = 2.5 s)
				RSTn_long_O		<=	'1';
			else
				RSTn_long_O		<=	'0';
				reset_long_cnt	<=	reset_long_cnt + 1;
			end if;
			
		end if;
	end process;
	
	--	INTERNAL CLOCK gneration...
	process(RSTn_I, CLK_50M_I)
		variable count	: integer range 0 to 63 ;
	begin
		if RSTn_I = '0' then
			clk_hf	<=	'0' ;
			clk_us	<=	'0' ;
			car_1us	<=	'0' ;
			count	:=	0 ;
		elsif rising_edge(CLK_50M_I) then
			clk_hf	<=	not clk_hf ;

			if count = 49 then
				car_1us	<=	'1' ;
				count	:=	0 ;
			else
				car_1us	<=	'0' ;
				count	:=	count + 1 ;
			end if;
				
			if count < 24 then
				clk_us	<=	'0' ;
			else
				clk_us	<=	'1' ;
			end if;
		end if;
	end process;

	--@@ Serial interface clock : 50 KHz
	process(RSTn_I, CLK_50M_I)
		variable count	: integer range 0 to 15 ;
	begin
		if RSTn_I = '0' then
			count	:=	0 ;
			clk_ser	<=	'0' ;
		elsif rising_edge(CLK_50M_I) then
			if car_1us = '1' then
				if count = 9 then
					count	:=	0 ;
					clk_ser	<=	not clk_ser ;
				else
					count	:=	count + 1 ;
				end if;
			end if;
		end if;
	end process;

	-- EEPROM I2C Clock : 250KHz up...
	process(RSTn_I, CLK_50M_I)
		variable count	: integer range 0 to 15 ;
	begin
		if RSTn_I = '0' then
			count	:=	0 ;
			i2c_clk	<=	'0' ;
		elsif rising_edge(CLK_50M_I) then
			if car_1us = '1' then
				if count = 3 then
					count	:=	0 ;
					i2c_clk	<=	not i2c_clk ;
				else
					count	:=	count + 1 ;
				end if;
			end if;
		end if;
	end process;
	
	--@@ 1-msec clock
	process(RSTn_I, CLK_50M_I)
		variable count	: integer range 0 to 511 ;
	begin
		if RSTn_I = '0' then
			count	:=	0 ;
			clk_ms	<=	'0' ;
		elsif rising_edge(CLK_50M_I) then
			if car_1us = '1' then
				if count = 499 then
					count	:=	0 ;
					clk_ms	<=	not clk_ms ;
				else
					count	:=	count + 1 ;
				end if;
			end if;
		end if;
	end process;
	
end behave ;

