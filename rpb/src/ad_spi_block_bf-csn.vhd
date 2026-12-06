--	SPI I/F Interface
library ieee ;
use ieee.std_logic_1164.all ;
use ieee.std_logic_arith.all ;
use ieee.std_logic_unsigned.all ;
use work.pkg_rpb.all;  

entity ad_spi_block is
port(
	RSTn_I		: in	std_logic ;
	CLK_GI		: in	CLK_Form ;  

	SPI_IF_GO 	: out	AD_SPI_IF_Form ;	
--	TOPSIG_GI   : in	TOPSIG_Form ;	
--	BND_TEST_GI : in  BND_TEST_Form ;
	NIOSREG_GI	: in	NIOSREG_Form   
);
end ad_spi_block ;

architecture behave of ad_spi_block is

	signal spi_csn				: std_logic;	
	signal spi_csn_f				: std_logic;	
	signal spi_csn_r				: std_logic;	
	signal spi_clk				: std_logic;		-- 25MHz
--ad9106	signal spi_if_bk_reg_v		: std_logic_vector(31 downto 0);	
--ad9106	signal spi_write_reg 		: std_logic_vector(31 downto 0);	
--	signal spi_if_bk_reg_v		: std_logic_vector(31 downto 0);	
	signal spi_write_reg 		: std_logic_vector(23 downto 0);	
	
--ad9106	signal spi_if_cnt			: integer range 0 to 127 ;
	signal spi_if_cnt			: integer range 0 to 31 ;
	signal spi_start			: std_logic_vector(3 downto 0);	
--	signal spi_read_cmd			: std_logic;	
--ad9106	signal spi_if_reg_v			: std_logic_vector(31 downto 0);	
--	signal spi_if_reg_v			: std_logic_vector(15 downto 0);	
	signal spi_if_reg_v			: std_logic_vector(23 downto 0);	
	signal spi_start_reg_v		: std_logic;	
--	signal spi_if_rd_time 	    : std_logic;	
	
begin

	spi_start_reg_v <= NIOSREG_GI.ad_spi_start_reg_v ; 
	spi_if_reg_v <= NIOSREG_GI.ad_spi_if_reg_v(23 downto 0);
	
--ad9106	SPI_IF_GO.spi_if_ing <= '1' when spi_if_cnt < 127 else '0';  
	SPI_IF_GO.spi_if_ing <= '1' when spi_if_cnt < 31 else '0';  
	SPI_IF_GO.spi_if_clk <= spi_clk; 
	spi_clk <= CLK_GI.main;

	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' then
			spi_start <= (others => '0') ;
		elsif spi_clk'event and spi_clk = '1' then
			spi_start(0) <= spi_start_reg_v ; 
			spi_start(3 downto 1) <= spi_start(2 downto 0) ; 
		end if;
	end process;
	
	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' then
--ad9106			spi_if_cnt	<= 127;
			spi_if_cnt	<= 31;
		elsif spi_clk'event and spi_clk = '1' then
			if spi_start(2 downto 1) = "10" then
				spi_if_cnt <= 0;
			else
--ad9106				if spi_if_cnt < 127 then
				if spi_if_cnt < 31 then
					spi_if_cnt <= spi_if_cnt + 1;
				end if;	
			end if;
		end if;
	end process;

-- ad9106 add	 
--	SPI_IF_GO.spi_if_rd_time <= spi_if_rd_time;  
--	process(RSTn_I, spi_clk)
--	begin
--		if RSTn_I = '0' then
--			spi_if_rd_time	<= '0';
--		elsif spi_clk'event and spi_clk = '1' then
--			if spi_if_cnt = 8 then
--				spi_if_rd_time <= '1';
--			elsif spi_if_cnt = 16 then
--				spi_if_rd_time <= '0';
--			end if;
--		end if;
--	end process;

--	AD_SPI_IF_GO.spi_if_csn <= spi_csn;
	SPI_IF_GO.spi_if_csn <= spi_csn_f and spi_csn_r;

--	process(RSTn_I, spi_clk)
--	begin
--		if RSTn_I = '0' then
--			spi_csn_r	<= '1';
--		elsif spi_clk'event and spi_clk = '1' then
--			if spi_if_cnt = 0 then
--				spi_csn_r <= '0';
----ad9106			elsif spi_if_cnt = 32 then
----			elsif spi_if_cnt = 16 then
--			elsif spi_if_cnt = 24 then
--				spi_csn_r <= '1';
--			end if;
--		end if;
--	end process;
	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' then
			spi_csn_r	<= '1';
		elsif spi_clk'event and spi_clk = '1' then
			if spi_if_cnt = 0 then
				spi_csn_r <= '0';
--ad9106			elsif spi_if_cnt = 32 then
--			elsif spi_if_cnt = 16 then
			elsif spi_if_cnt = 24 then
				spi_csn_r <= '1';
			end if;
		end if;
	end process;

--	process(RSTn_I, spi_clk)
--	begin
--		if RSTn_I = '0' then
--			spi_csn_f	<= '1';
----falling		elsif spi_clk'event and spi_clk = '1' then
--		elsif spi_clk'event and spi_clk = '0' then
--			if spi_if_cnt = 0 then
--				spi_csn_f <= '0';
----ad9106			elsif spi_if_cnt = 32 then
----			elsif spi_if_cnt = 16 then
--			elsif spi_if_cnt = 23 then
--				spi_csn_f <= '1';
--			end if;
--		end if;
--	end process;
	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' then
			spi_csn_f	<= '1';
--falling		elsif spi_clk'event and spi_clk = '1' then
		elsif spi_clk'event and spi_clk = '0' then
			if spi_if_cnt = 0 then
				spi_csn_f <= '0';
--ad9106			elsif spi_if_cnt = 32 then
--			elsif spi_if_cnt = 16 then
			elsif spi_if_cnt = 23 then
				spi_csn_f <= '1';
			end if;
		end if;
	end process;
	
--ad9106	SPI_IF_GO.spi_if_mosi <= spi_write_reg(31);	
--	AD_SPI_IF_GO.spi_if_mosi <= spi_write_reg(15);	
	SPI_IF_GO.spi_if_mosi <= spi_write_reg(23);	
--	AD_SPI_IF_GO.spi_read_cmd <= spi_read_cmd;
	


	process(RSTn_I, spi_clk)
	begin
		if RSTn_I = '0' then
			spi_write_reg	<= (others => '0') ;
--			spi_read_cmd <= '0'; -- '1' read, '0' write
		elsif spi_clk'event and spi_clk = '0' then
			if spi_if_cnt = 1 then
				spi_write_reg <= spi_if_reg_v; 
--ad9106				spi_read_cmd <= spi_if_reg_v(31); 
--				spi_read_cmd <= spi_if_reg_v(15); 
--ad9106			elsif spi_if_cnt > 1 and spi_if_cnt < 33 then 
--			elsif spi_if_cnt > 1 and spi_if_cnt < 17 then 
			elsif spi_if_cnt > 1 and spi_if_cnt < 25 then 
				spi_write_reg(0) <= '0';
--ad9106				spi_write_reg(31 downto 1) <= spi_write_reg(30 downto 0);
				spi_write_reg(23 downto 1) <= spi_write_reg(22 downto 0);
			end if;
		end if;
	end process;
	
-- 	SPI_IF_GO.spi_if_bk_reg_v <= X"0000" & spi_if_bk_reg_v(15 downto 0);
-- 	process(RSTn_I, spi_clk)
-- 	begin
-- 		if RSTn_I = '0' then
-- 			spi_if_bk_reg_v	<= (others => '0') ;
-- 		elsif spi_clk'event and spi_clk = '1' then
-- --ad9106			if spi_if_cnt > 17 and spi_if_cnt < 34 then -- 17~32
-- 			if spi_if_cnt > 9 and spi_if_cnt < 18 then -- 17~32
-- 				if spi_read_cmd = '1' then -- read
-- --ad9106					spi_if_bk_reg_v(15 downto 1) <= spi_if_bk_reg_v(14 downto 0);
-- 					spi_if_bk_reg_v(7 downto 1) <= spi_if_bk_reg_v(6 downto 0);
-- 					spi_if_bk_reg_v(0) <= TOPSIG_GI.spi_miso;
-- 				end if;
-- 			end if;
-- --ad9106			spi_if_bk_reg_v(31 downto 16) <= X"0000";
-- 			spi_if_bk_reg_v(15 downto 8) <= X"00";
-- 		end if;
-- 	end process;


  
end behave ;