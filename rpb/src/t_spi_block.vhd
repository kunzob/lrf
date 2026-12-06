--	SPI I/F Interface
library ieee ;
use ieee.std_logic_1164.all ;
use ieee.std_logic_arith.all ;
use ieee.std_logic_unsigned.all ;
use work.pkg_rpb.all;  

entity t_spi_block is
port(
	RSTn_I		: in	std_logic ;
	CLK_GI		: in	CLK_Form ;  

	T_SPI_IF_GO	: out	T_SPI_IF_Form ;	
	TOPSIG_GI   : in	TOPSIG_Form ;
	NIOSREG_GI	: in	NIOSREG_Form   
);
end t_spi_block ;

architecture behave of t_spi_block is

	signal spi_csn				: std_logic;	
	signal spi_csn_a				: std_logic;		-- 6.25MHz
	signal spi_clk				: std_logic;		-- 6.25MHz
	signal spi_clk_cnt			: std_logic_vector(2 downto 0);		-- (2) 6.25 12.5 25MHz
	signal spi_if_bk_reg_v		: std_logic_vector(7 downto 0);	
	signal spi_write_reg 		: std_logic_vector(15 downto 0);	
	-- d15 | d14 d13 d12 d11 d10 d9  d8  | d7  d6  d5  d4  d3  d2  d1  d0
	-- RW  | AD6 AD5 AD4 AD3 AD2 AD1 AD0 | DI7 DI6 DI5 DI4 DI3 DI2 DI1 DI0
	
	signal spi_if_cnt			: integer range 0 to 40 ;
	signal spi_start			: std_logic_vector(3 downto 0);	
	signal spi_read_cmd			: std_logic;	
	signal spi_csn_cnt			: std_logic_vector(2 downto 0);	
	signal spi_csn_sel			: std_logic;	
	
	
begin

 -- mode ‘00’ and ‘11’ is determined by the value of SCK 
 -- after the CSB falling edge.
 
 -- spi setting : CS(Chip Select) - Low when power on
 -- spi3 wire : SDO floating or connect with gnd
 

 
	T_SPI_IF_GO.spi_if_ing <= '1' when spi_if_cnt < 40 else '0';  
	T_SPI_IF_GO.spi_if_clk <= not spi_clk_cnt(2) or spi_csn;  -- max 10MHz -- 50/8 = 6.25MHz used
	spi_clk <= spi_clk_cnt(2);   -- max 10MHz -- 50/8 = 6.25MHz used
--	process(RSTn_I, CLK_GI.main)
	process(CLK_GI.main)
	begin
--		if RSTn_I = '0' then
--			spi_clk_cnt	<= (others => '0') ;
--		elsif CLK_GI.main'event and CLK_GI.main = '1' then
		if CLK_GI.main'event and CLK_GI.main = '1' then
			spi_clk_cnt <= spi_clk_cnt + '1';
		end if;
	end process;		 
	
--	process(RSTn_I, spi_clk)
--	begin
--		if RSTn_I = '0' then
--			spi_start <= (others => '0') ;
--		elsif spi_clk'event and spi_clk = '1' then
--			spi_start(0) <= NIOSREG_GI.tspi_start_reg_v ;
--			spi_start(3 downto 1) <= spi_start(2 downto 0) ; 
--		end if;
--	end process;

	process(NIOSREG_GI.tspi_start_reg_v, spi_clk)
	begin
		if NIOSREG_GI.tspi_start_reg_v = '1' then
			spi_start <= "0001" ;
		elsif spi_clk'event and spi_clk = '1' then
			if RSTn_I = '0' then
				spi_start <= "0000" ;
			else
				spi_start(0) <= '0' ;
				spi_start(3 downto 1) <= spi_start(2 downto 0) ; 
			end if;
		end if;
	end process;


	
	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' then
			spi_if_cnt	<= 23;
--			spi_if_cnt	<= 39;
		elsif spi_clk'event and spi_clk = '1' then
--			if spi_start(1 downto 0) = "01" then
			if spi_start(1 downto 0) = "10" then
				spi_if_cnt <= 0;
			else
				if spi_if_cnt < 23 then
--				if spi_if_cnt < 39 then
					spi_if_cnt <= spi_if_cnt + 1;
				end if;	
			end if;
		end if;
	end process;

--	T_SPI_IF_GO.spi_if_csn_ab <= spi_csn and spi_csn_a and spi_csn_sel; -- Low when power on
	T_SPI_IF_GO.spi_if_csn_ab <= spi_csn_a and spi_csn_sel; -- Low when power on
--	T_SPI_IF_GO.spi_if_csn <= spi_csn and spi_csn_sel; -- Low when power on
	T_SPI_IF_GO.spi_if_csn <= spi_csn ; -- Low when power on
	
	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' or NIOSREG_GI.pwr_ru_3_3v_v = '0' then
			spi_csn_cnt	<= (others => '0') ;		
			spi_csn_sel	<= '0';
		elsif spi_clk'event and spi_clk = '1' then
			spi_csn_cnt(2 downto 1)	<= spi_csn_cnt(1 downto 0);
			spi_csn_cnt(0) <= '1';
			spi_csn_sel <= spi_csn_cnt(2) and spi_csn_cnt(1);
		end if;
	end process;
	
	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' then
			spi_csn	<= '1';
		elsif spi_clk'event and spi_clk = '1' then
			if spi_if_cnt = 0 then
				spi_csn <= '0';
			elsif spi_if_cnt = 16 then
				spi_csn <= '1';
				
--			elsif spi_if_cnt = 20 and spi_read_cmd = '1' then
--				spi_csn <= '0';
--			elsif spi_if_cnt = 36 then
--				spi_csn <= '1';
				
			end if;
	end if;
	end process;
	process(RSTn_I, spi_clk) -- spi_csn_cnt(2 downto 1))
	begin
		if RSTn_I = '0' then
			spi_csn_a	<= '1';
--		elsif spi_csn_cnt(1)'event and spi_csn_cnt(1) = '1' then
		elsif spi_clk'event and spi_clk = '0' then
--			if spi_if_cnt = 0 then 
--				if spi_csn_cnt(2) = '0' then
--					spi_csn_a <= '0';
--				end if;
			if spi_if_cnt = 0 then 
				spi_csn_a <= '0';
			elsif spi_if_cnt = 17 then
				spi_csn_a <= '1';
			end if;
	end if;
	end process;
	
--	T_SPI_IF_GO.spi_if_mosi <= spi_write_reg(23);	
	T_SPI_IF_GO.spi_if_mosi <= spi_write_reg(15);	
	T_SPI_IF_GO.spi_read_cmd <= spi_read_cmd;
	
	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' then
			spi_write_reg	<= (others => '1') ;
			spi_read_cmd <= '0'; -- '1' read, '0' write
		elsif spi_clk'event and spi_clk = '1' then
			if spi_if_cnt = 0 then
				spi_write_reg <= NIOSREG_GI.t_spi_if_reg_v(15 downto 0);
				spi_read_cmd <= NIOSREG_GI.t_spi_if_reg_v(15); -- RW = ‘0’ for write and RW = ‘1’ for read
			elsif spi_if_cnt > 0 and spi_if_cnt < 16 then
				spi_write_reg(0) <= '0';
				spi_write_reg(15 downto 1) <= spi_write_reg(14 downto 0);

--			elsif spi_if_cnt = 20 then
--				spi_write_reg <= NIOSREG_GI.t_spi_if_reg_v(15 downto 0);
--			elsif spi_if_cnt > 20 and spi_if_cnt < 36 then
--				spi_write_reg(0) <= '0';
--				spi_write_reg(15 downto 1) <= spi_write_reg(14 downto 0);
				
			end if;
		end if;
	end process;
	
	T_SPI_IF_GO.spi_if_bk_reg_v <= X"000000" & spi_if_bk_reg_v;
	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' or spi_start(1 downto 0) = "01" then
			spi_if_bk_reg_v	<= (others => '0') ;
--		elsif spi_clk'event and spi_clk = '1' then
		elsif spi_clk'event and spi_clk = '0' then
			if spi_if_cnt > 8 and spi_if_cnt < 17 then -- 9 ~ 16 (8bits)
				if spi_read_cmd = '1' then -- read
					spi_if_bk_reg_v(7 downto 1) <= spi_if_bk_reg_v(6 downto 0);
					spi_if_bk_reg_v(0) <= TOPSIG_GI.t_spi_miso;
				end if;
--			elsif spi_if_cnt > 28 and spi_if_cnt < 37 then -- 9 ~ 16 (8bits)
--				if spi_read_cmd = '1' then -- read
--					spi_if_bk_reg_v(7 downto 1) <= spi_if_bk_reg_v(6 downto 0);
--					spi_if_bk_reg_v(0) <= TOPSIG_GI.spi_miso;
--				end if;				
			end if;
		end if;
	end process;
  
end behave ;