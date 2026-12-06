--	Top of SFP I2C Interface
library ieee ;
use ieee.std_logic_1164.all ;
use ieee.std_logic_arith.all ;
use ieee.std_logic_unsigned.all ;
use work.pkg_rpb.all;  

entity i2c_block is
port(
	RSTn_I		: in	std_logic ;
	CLK_GI		: in	CLK_Form ;    

	I2CRES_GO	: out	I2CRES_Form ;
	I2C_SCK_O	: out	std_logic ;
	I2C_SDA_IO	: inout	std_logic ;
	
    TOPSIG_GI   : in  TOPSIG_Form ;
	NIOSREG_GI	: in	NIOSREG_Form   
);
end i2c_block ;

architecture behave of i2c_block is

-- fSCL(MAX) Maximum SCL Clock Frequency 400 KHz
	component I2c_start_control is
	generic(
--	  I2C_CLK_CNT		: in	integer := 62;	-- 100KHz 60KHz(66.67M/556)
--	  START_WIDTH		: in	integer := 499	-- 7 ~ 8-clock periods for I2C clock
	  I2C_CLK_CNT		: in	integer := 31;	-- 200KHz
	  START_WIDTH		: in	integer := 249	-- 
	);
	port(
		RST_N_I			: in	std_logic;
		CLK_50M_I		: in	std_logic;
		CLR_BUSY_I		: in	std_logic;
		I2C_CSN_I		: in	std_logic;		-- active "L"
		I2C_CLK_O		: out	std_logic;		-- 60KHz
		I2C_START_O		: out	std_logic;		-- active "H"
		BUSY_O			: out	std_logic
		);
	end component;

	component ltc2990_i2c_read is
	port(
		RST_N_I			: in	std_logic;
		CLK_I			: in	std_logic;			-- Under 15KHz rates...
		RD_START_I		: in	std_logic;
		ADDR_VI			: in	std_logic_vector(7 downto 0);
		COMMAND_VI		: in	std_logic_vector(7 downto 0);
		WRDATA_VI		: in 	std_logic_vector(7 downto 0);	
		rw_check_I		: in	std_logic;
		DATA_DIR_O		: out	std_logic;
		SDA_I			: in	std_logic;
		SCK_O			: out	std_logic;
		SDA_O			: out	std_logic;
		CLR_BUSY_O		: out	std_logic;
		FAIL_O			: out	std_logic;
		RD_DATA_VO		: out	std_logic_vector(7 downto 0)
		);
	end component;

	signal i2c_clk				: std_logic;		-- 60KHz
	signal i2c_start			: std_logic;		-- active "H"
	signal addr_v, command_v, WRDATA_V	: std_logic_vector(7 downto 0);	
	signal rw_check				: std_logic;	
	signal clr_busy				: std_logic;
	signal rd_data_v			: std_logic_vector(7 downto 0);
	signal busy, fail			: std_logic;
	signal sck, data_dir		: std_logic ;
	signal sda_out,sda_in		: std_logic ;
	
begin

	I2CRES_GO.busy		<=	busy ;
	I2CRES_GO.fail		<=	fail ;
	I2CRES_GO.rd_data_v	<=	rd_data_v ;
	I2C_SCK_O	<=	sck ;	

	I2C_SDA_IO	<=	sda_out	  when data_dir = '1' else 'Z' ;  
	sda_in			<=	I2C_SDA_IO	;

	I2c_start_control_a : I2c_start_control
	generic map(
--	I2C_CLK_CNT		=> 62,
--	START_WIDTH		=> 499	
	I2C_CLK_CNT		=> 31,
	START_WIDTH		=> 249	
	)
	port map(
		RST_N_I			=>	RSTn_I				,	--: in	std_logic;
		CLK_50M_I		=>	CLK_GI.main			,	--: in	std_logic;
		CLR_BUSY_I		=>	clr_busy			,	--: in	std_logic;
		I2C_CSN_I		=>	NIOSREG_GI.i2c_csn	,	--: in	std_logic;		-- active "L"
		I2C_CLK_O		=>	i2c_clk				,	--: out	std_logic;		-- 60KHz
		I2C_START_O		=>	i2c_start			,	--: out	std_logic;		-- active "H"
		BUSY_O			=>	busy					--: out	std_logic
		);

	addr_v		 <=	NIOSREG_GI.i2c_wrdata_v(15 downto 8);
	command_v	 <=	NIOSREG_GI.i2c_wrdata_v(7 downto 0);
	WRDATA_V	 <=	NIOSREG_GI.i2c_wrdata_v2;	
	rw_check	 <= NIOSREG_GI.i2c_rw_sel(0);
		
	ltc2990_i2c_read_a : ltc2990_i2c_read
	port map(
		RST_N_I			=>	RSTn_I			,	--: in	std_logic;
		CLK_I			=>	i2c_clk			,	--: in	std_logic;			-- Under 15KHz rates...
		RD_START_I		=>	i2c_start		,	--: in	std_logic;
		ADDR_VI			=>	addr_v			,	--: in	std_logic_vector(7 downto 0);
		COMMAND_VI		=>	command_v		,	--: in	std_logic_vector(7 downto 0);
		WRDATA_VI		=> 	WRDATA_V		,	--: in	std_logic_vector(7 downto 0);
		rw_check_I		=> 	rw_check		,	--: in	std_logic_vector(7 downto 0);
		DATA_DIR_O		=>	data_dir		,	--: out	std_logic;
		SDA_I			=>	sda_in			,	--: in	std_logic;
		SCK_O			=>	sck				,	--: out	std_logic;
		SDA_O			=>	sda_out			,	--: out	std_logic;
		CLR_BUSY_O		=>	clr_busy		,	--: out	std_logic;
		FAIL_O			=>	fail			,	--: out	std_logic;
		RD_DATA_VO		=>	rd_data_v			--: out	std_logic_vector(7 downto 0)
		);
  
end behave ;


--------------------------------------------------------------
	-- I2c_start_control of i2c_block--
--------------------------------------------------------------

library ieee ;
use ieee.std_logic_1164.all ;
use ieee.std_logic_unsigned.all ;
use ieee.std_logic_arith.all ;

entity I2c_start_control is
generic(
--	I2C_CLK_CNT		: in	integer := 62;	-- 100KHz(66.67M/556)
--	START_WIDTH		: in	integer := 499	-- 7 ~ 8-clock periods for I2C clock
	I2C_CLK_CNT		: in	integer := 31;	-- 200KHz(66.67M/556)
	START_WIDTH		: in	integer := 249	-- 7 ~ 8-clock periods for I2C clock
);
port(
	RST_N_I			: in	std_logic;
	CLK_50M_I		: in	std_logic;
	CLR_BUSY_I		: in	std_logic;		-- active "H"
	I2C_CSN_I		: in	std_logic;		-- active "L"
	I2C_CLK_O		: out	std_logic;		-- 60KHz
	I2C_START_O		: out	std_logic;		-- active "H"
	BUSY_O			: out	std_logic
	);
end I2c_start_control ;

architecture behave of I2c_start_control is
	signal i2ccon_clk	: std_logic;
	signal csn_vec		: std_logic_vector(3 downto 0);
	signal cs_st		: std_logic;
	signal i2c_start	: std_logic;
	signal i2c_cnt		: integer range 0 to I2C_CLK_CNT+1;
	signal start_cnt	: integer range 0 to START_WIDTH+1;

begin
	process(RST_N_I, CLK_50M_I)
	begin
		if RST_N_I = '0' then
			i2c_cnt		<= 0;
			i2ccon_clk	<= '0';
		elsif CLK_50M_I'event and CLK_50M_I = '1' then
			if i2c_cnt = I2C_CLK_CNT then
				i2c_cnt		<= 0;
				i2ccon_clk	<= not i2ccon_clk;
			else
				i2c_cnt		<= i2c_cnt + 1;
			end if;
		end if;
	end process;

	I2C_CLK_O	<= i2ccon_clk;

	process(I2C_CSN_I, CLK_50M_I)
	begin
		if I2C_CSN_I = '0' then
			csn_vec	<= "0000";
			cs_st	<= '0';
		elsif CLK_50M_I'event and CLK_50M_I = '1' then
			csn_vec	<= csn_vec(2 downto 0) & '1';
			
			if csn_vec = "0111" then
				cs_st	<= '1';
			else
				cs_st	<= '0';
			end if;
		end if;
	end process;
	
	process(RST_N_I, CLR_BUSY_I, cs_st)
	begin
		if RST_N_I = '0' or CLR_BUSY_I = '1' then
			BUSY_O	<=	'0';
		elsif rising_edge(cs_st) then
			BUSY_O	<=	'1';
		end if;
	end process;

	process(RST_N_I, cs_st, CLK_50M_I)
	begin
		if RST_N_I = '0' then
			start_cnt	<= START_WIDTH;
			i2c_start	<= '0';
		elsif cs_st = '1' then
			start_cnt	<= 0;
			i2c_start	<= '0';
		elsif CLK_50M_I'event and CLK_50M_I = '1' then
			if start_cnt = START_WIDTH then
				i2c_start	<= '0';
			else
				i2c_start	<= '1';
				start_cnt	<= start_cnt + 1;
			end if;
		end if;
	end process;

	I2C_START_O	<= i2c_start;

end behave ;

--------------------------------------------------------------
	-- ltc2990_i2c_read of i2c_block--
--------------------------------------------------------------
library ieee ;
use ieee.std_logic_1164.all ;
use ieee.std_logic_unsigned.all ;
use ieee.std_logic_arith.all ;

entity ltc2990_i2c_read is
port(
	RST_N_I			: in	std_logic;
	CLK_I			: in	std_logic;			
	RD_START_I		: in	std_logic;
	ADDR_VI			: in	std_logic_vector(7 downto 0);
	COMMAND_VI		: in	std_logic_vector(7 downto 0);
	WRDATA_VI		: in 	std_logic_vector(7 downto 0);	
	rw_check_I		: in	std_logic;							
	DATA_DIR_O		: out	std_logic;
	SDA_I			: in	std_logic;
	SCK_O			: out	std_logic;
	SDA_O			: out	std_logic;
	CLR_BUSY_O		: out	std_logic;
	FAIL_O			: out	std_logic;
	RD_DATA_VO		: out	std_logic_vector(7 downto 0)
	);
end ltc2990_i2c_read ;

architecture behave of ltc2990_i2c_read is
	constant IDLE_ST	: std_logic_vector(2 downto 0) := "000";
	constant START_ST	: std_logic_vector(2 downto 0) := "001";
	constant WR_ST		: std_logic_vector(2 downto 0) := "010";
	constant WAITRDY	: std_logic_vector(2 downto 0) := "011";
	constant RSTA_ST	: std_logic_vector(2 downto 0) := "100";
	constant RWR_ST		: std_logic_vector(2 downto 0) := "101";
	constant RD_ST		: std_logic_vector(2 downto 0) := "110";
	constant STOP_ST	: std_logic_vector(2 downto 0) := "111";
	constant WR_ST0		: std_logic_vector(1 downto 0) := "00";
	constant WR_ST1		: std_logic_vector(1 downto 0) := "01";
	constant WR_ST2		: std_logic_vector(1 downto 0) := "10";
	constant WR_ST3		: std_logic_vector(1 downto 0) := "11";

	constant RD_ST0		: std_logic_vector(2 downto 0) := "000"; 
	constant RD_ST1		: std_logic_vector(2 downto 0) := "001"; 
	constant RD_ST2		: std_logic_vector(2 downto 0) := "010"; 
	constant RD_ST3		: std_logic_vector(2 downto 0) := "100"; 
	constant RD_ST4		: std_logic_vector(2 downto 0) := "101"; 
	constant RD_ST5		: std_logic_vector(2 downto 0) := "111"; 
	
	signal i2c_st		: std_logic_vector(2 downto 0) := IDLE_ST;
	signal wr_status	: std_logic_vector(1 downto 0) := WR_ST0;
	signal rd_status	: std_logic_vector(2 downto 0) := RD_ST0;
	
	type ar0_to_3vec8 is array (0 to 3) of std_logic_vector(7 downto 0);   
	signal wr_avec		: ar0_to_3vec8;		
	signal rwr_vec		: std_logic_vector(7 downto 0);
	signal data_dir		: std_logic;
	signal sck			: std_logic;
	signal sda			: std_logic;
	signal clr_busy		: std_logic;
	signal fail			: std_logic;
	signal duty_cal		: std_logic;
	signal ack_sts		: std_logic;
	signal sta_sts		: std_logic;
	signal data_cnt		: integer range 0 to 15;
	signal data_vec		: std_logic_vector(7 downto 0);
	signal wrvec_cnt	: integer range 0 to 3;
	signal fail_cnt		: integer range 0 to 127;
	signal wait_cnt		: integer range 0 to 63;
	signal rdata_vec	: std_logic_vector(7 downto 0);
	signal rw_check		: std_logic;

	signal rd_data_msb, rd_data_lsb : std_logic_vector(7 downto 0);
	
begin
	 
	wr_avec(0)	<= ADDR_VI;						--Addrcmd_VI(15 downto 8);		--X"98"	
	wr_avec(1)	<= COMMAND_VI;					--Addrcmd_VI(7 downto 0);			
	--X"0R"; R 4bits register 
	-- "1" Control or "2" TRIGGER read/write / 
		-- Control Register
			-- b7 Temperature Format Temperature Reported In; Celsius = 0 (Default), Kelvin = 1
			-- b6 Repeat/Single Repeated Acquisition = 0 (Default), Single Acquisition = 1
			-- b[4:3] "00" Temp "11" All Measurements per Mode[2:0] = b[2:0]
			-- b[2:0] "111" V1, V2, V3, V4
	-- other read only 
		-- 0h STATUS
			-- b6 VCC Ready -- '1' new data
			-- b5 V4 Ready 
			-- b4 V3 Ready
			-- b3 V2 Ready
			-- b2 V1 Ready
			-- b1 Temp Ready
			-- b0 Busy* -- '1' busy
		-- 4h Temp (MSB)
		-- 5h Temp (LSB)
		-- 6h V1 (MSB)
		-- 7h V1 (LSB)
		-- 8h V2 (MSB)
		-- 9h V2 (LSB)
		-- ah V3 (MSB)
		-- bh V3 (LSB)
		-- ch V4 (MSB)
		-- dh V4 (LSB)
		-- eh Vcc (MSB)
		-- fh Vcc (LSB)
	wr_avec(2)	<= WRDATA_VI;					
	wr_avec(3)	<= WRDATA_VI;				
	rwr_vec		<= ADDR_VI(7 downto 1) & '1';	--Addrcmd_VI(15 downto 9) & '1';	--X"99";		
	
	rw_check	<=	rw_check_I; --'0' when  = '0' else '1'; -- '0' write / '1' read

	process(RST_N_I, CLK_I)
	begin
		if RST_N_I = '0' then
			i2c_st		<= IDLE_ST;
			data_dir	<= '1';
			sck			<= '1';
			sda			<= '1';
			clr_busy	<= '0';
			fail		<= '0';
			duty_cal	<= '0';
			sta_sts		<= '0';
			ack_sts		<= '0';
			data_vec	<= X"00";
			data_cnt	<= 0;
			fail_cnt	<= 0;
			wait_cnt	<= 0;
			rdata_vec	<= X"00";
			wrvec_cnt	<= 0;
		elsif CLK_I'event and CLK_I = '1' then
			case i2c_st is
				when IDLE_ST	=>
					if RD_START_I = '1' then
						i2c_st		<= START_ST;
						clr_busy	<= '0';
						fail		<= '0';
					else
						data_dir	<= '1';
						sda			<= '1';
						sck			<= '1';
						clr_busy	<= '0';
						duty_cal	<= '0';
						sta_sts		<= '0';
						ack_sts		<= '0';
						data_vec	<= X"00";
						data_cnt	<= 0;
						fail_cnt	<= 0;
						wait_cnt	<= 0;
						wrvec_cnt	<= 0;
					end if;

				when START_ST	=>			-- Start condition...
					if sta_sts = '0' then
						sda			<= '0';
						sta_sts		<= '1';
					else
						sck			<= '0';
						sta_sts		<= '0';
						i2c_st		<= WR_ST;
					end if;

				when WR_ST	=>			-- Write Address and Command...
					case wr_status is
						when WR_ST0	=>
							data_vec	<= wr_avec(wrvec_cnt);
							data_dir	<= '1';
							data_cnt	<= 0;
							wr_status	<= WR_ST1;
						when WR_ST1	=>
							if data_cnt < 8 then
								sda			<= data_vec(7);
								data_cnt	<= data_cnt + 1;
								wr_status	<= WR_ST2;
							else
								data_dir	<= '0';
								wr_status	<= WR_ST3;
							end if;
						when WR_ST2	=>
							if sck = '1' and duty_cal = '1' then
								sck			<= '0';
								duty_cal	<= '0';
								wr_status	<= WR_ST1;
							elsif sck = '1' and duty_cal = '0' then
								duty_cal	<= '1';
							else
								sck			<= '1';
								data_vec	<= data_vec(6 downto 0) & '0';
							end if;

						when WR_ST3	=>
							if ack_sts = '0' and duty_cal = '0' then
								sck			<= '1';
								duty_cal	<= '1';
							elsif ack_sts = '0' and duty_cal = '1' then
								duty_cal	<= '0';
								ack_sts		<= '1';
							else
								if SDA_I = '0' then
									sck			<= '0';
									fail_cnt	<= 0;
									ack_sts		<= '0';
									data_cnt	<= 0;
									wr_status	<= WR_ST0;
									if rw_check = '1' then  -- read
										if wrvec_cnt = 1 then
											wrvec_cnt	<= 0;
											sda			<= '0';
											i2c_st		<= WAITRDY;
										else
											wrvec_cnt	<= wrvec_cnt + 1;
										end if;
									else 		 
										if wrvec_cnt = 3 then		 
											data_dir	<= '1';
											sck			<= '0';
											sda			<= '0';
											wr_status	<= WR_ST0;
											i2c_st		<= STOP_ST;
										else
											wrvec_cnt	<= wrvec_cnt + 1;
										end if;	
									end if;
								else
									if fail_cnt = 30 then
										fail_cnt	<= 0;
										fail		<= '1';
										data_dir	<= '1';
										sck			<= '0';
										sda			<= '0';
										wr_status	<= WR_ST0;
										i2c_st		<= STOP_ST;
									else
										fail_cnt	<= fail_cnt + 1;
									end if;
								end if;
							end if;
						when others	=>
							sck			<= '0';
							sda			<= '0';
							data_dir	<= '1';
							wr_status	<= WR_ST0;
							i2c_st		<= STOP_ST;
					end case;

				when WAITRDY	=>			-- Waiting for ready...
					if wait_cnt = 20 then
						wait_cnt	<= 0;
						i2c_st		<= RSTA_ST;
					else
						sda			<= '1';
						data_dir	<= '1';
						wait_cnt	<= wait_cnt + 1;
						if sck = '0' and sda = '1' then
							sck		<= '1';
						end if;
					end if;

				when RSTA_ST	=>			-- Repeated start condition...
					if sta_sts = '0' then
						sda		<= '0';
						sta_sts	<= '1';
					else
						sck		<= '0';
						sta_sts	<= '0';
						i2c_st	<= RWR_ST;
					end if;
					
						
						
						
				when RWR_ST	=>				-- Write read address...
					case wr_status is
						when WR_ST0	=>
							data_vec	<= rwr_vec;
							data_cnt	<= 0;
							wr_status	<= WR_ST1;
						when WR_ST1	=>
							if data_cnt < 8 then
								sda			<= data_vec(7);
								data_cnt	<= data_cnt + 1;
								wr_status	<= WR_ST2;
							else
								data_dir	<= '0';
								wr_status	<= WR_ST3;
							end if;
						when WR_ST2	=>
							if sck = '1' and duty_cal = '1' then
								sck			<= '0';
								duty_cal	<= '0';
								wr_status	<= WR_ST1;
							elsif sck = '1' and duty_cal = '0' then
								duty_cal	<= '1';
							else
								sck			<= '1';
								data_vec	<= data_vec(6 downto 0) & '0';
							end if;		
						when WR_ST3	=>			-- Waiting for ACK 
							if ack_sts = '0' and duty_cal = '0' then
								sck			<= '1';
								duty_cal	<= '1';
							elsif ack_sts = '0' and duty_cal = '1' then
								duty_cal	<= '0';
								ack_sts		<= '1';
							else
								if SDA_I = '0' then
									sck			<= '0';
									data_dir	<= '0';
									fail_cnt	<= 0;
									ack_sts		<= '0';
									data_cnt	<= 0;
									rdata_vec	<= X"ff";
									wr_status	<= WR_ST0;
									i2c_st		<= RD_ST;
								else
									if fail_cnt = 100 then
										fail_cnt	<= 0;
										fail		<= '1';
										data_dir	<= '1';
										ack_sts		<= '0';
										sck			<= '0';
										sda			<= '0';
										data_cnt	<= 0;
										wr_status	<= WR_ST0;
										i2c_st		<= STOP_ST;
									else
										fail_cnt	<= fail_cnt + 1;
									end if;
								end if;
							end if;							
						when others	=>
							sck			<= '0';
							sda			<= '0';
							data_dir	<= '1';
							wr_status	<= WR_ST0;
							i2c_st		<= STOP_ST;
					end case;
					
				when RD_ST	=>				-- Read data...
					case rd_status is
						when RD_ST0	=>
							if data_cnt < 8 then
								if sck = '0' and duty_cal = '0' then
									duty_cal	<= '1';
								elsif sck = '0' and duty_cal = '1' then
									duty_cal	<= '0';
									sck			<= '1';
								elsif sck = '1' and duty_cal = '0' then
									rdata_vec	<= rdata_vec(6 downto 0) & SDA_I;
									duty_cal	<= '1';
								else
									duty_cal	<= '0';
									sck			<= '0';
									data_cnt	<= data_cnt + 1;
								end if;
							else
								data_dir	<= '1';
								sda			<= '0';
								data_cnt	<= 0;
								rd_status	<= RD_ST1;
							end if;
						when RD_ST1	=>		-- NACK processing...
							if sck = '0' then
								sck			<= '1';
							elsif sck = '1' and duty_cal = '0' then
								duty_cal	<= '1';
							else
								duty_cal	<= '0';
								sck			<= '0';
								rd_status	<= RD_ST3;
							end if;		
							
--add by moon
						when RD_ST3	=>
							if data_cnt < 8 then
								if sck = '0' and duty_cal = '0' then
									duty_cal	<= '1';
								elsif sck = '0' and duty_cal = '1' then
									duty_cal	<= '0';
									sck			<= '1';
								elsif sck = '1' and duty_cal = '0' then
--m									rdata_vec	<= rdata_vec(6 downto 0) & SDA_I;
									duty_cal	<= '1';
								else
									duty_cal	<= '0';
									sck			<= '0';
									data_cnt	<= data_cnt + 1;
								end if;
							else
								data_dir	<= '1';
								sda			<= '1';
								data_cnt	<= 0;
								rd_status	<= RD_ST4;
							end if;
						when RD_ST4	=>		-- NACK processing...
							if sck = '0' then
								sck			<= '1';
							elsif sck = '1' and duty_cal = '0' then
								duty_cal	<= '1';
							else
								duty_cal	<= '0';
								sck			<= '0';
								rd_status	<= RD_ST5;
							end if;							
							
						when RD_ST5	=>		-- Release data line...
							sda			<= '0';
							sck			<= '0';
							data_dir	<= '1';
							rd_status	<= RD_ST0;
							i2c_st		<= STOP_ST;
						when others	=>
							sck			<= '0';
							sda			<= '0';
							data_dir	<= '1';
							rd_status	<= RD_ST0;
							i2c_st		<= STOP_ST;
					end case;

				when STOP_ST	=>			-- Stop condition...
					if sck = '0' and sda = '0' and duty_cal = '0' then
						duty_cal	<= '1';
					elsif sck = '0' and sda = '0' and duty_cal = '1' then
						duty_cal	<= '0';
						sck			<= '1';
					elsif sck = '1' and sda = '0' then
						sda			<= '1';
						RD_DATA_VO	<= rdata_vec;
					else
						clr_busy	<= '1';
						i2c_st		<= IDLE_ST;
					end if;

				when others	=>
					i2c_st	<= IDLE_ST;
			end case;
		end if;
	end process;
	
	DATA_DIR_O	<= data_dir;
	SCK_O		<= sck;
	SDA_O		<= sda;
	CLR_BUSY_O	<= clr_busy;
	FAIL_O		<= fail;

end behave ;




