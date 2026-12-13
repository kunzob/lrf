--  Loopback Count Test block
library ieee ; 
use ieee.std_logic_1164.all ;
use ieee.std_logic_arith.all ;  
use ieee.std_logic_unsigned.all ;  
use ieee.numeric_std.all;
use work.pkg_rpb.all;  
        
entity TEST_SIG_block is      
port(
  RSTn_I      : in  std_logic ;
  
  CLK_GI      : in  CLK_form ;
  NIOSREG_GI  : in  NIOSREG_Form ;
  BND_TEST_GI : in  BND_TEST_Form ;
  TEST_SIG_GO : out  TEST_SIG_Form ;  
  TEST_O      : out  std_logic_vector(3 downto 0)      
);
end TEST_SIG_block ;

architecture behave of TEST_SIG_block is
  
    signal pls_7500_cnt		: integer range 0 to 4000 ;  
    signal dpram_wraddress_cnt    : std_logic_vector(11 downto 0) ;  
    signal bnd_frm_cnt    : std_logic_vector(3 downto 0) ;  -- 1, 5, a
    signal pls_frm_cnt    : std_logic_vector(7 downto 0) ;  -- 0~149 (150), 0~0x95  
    signal bnd_test_end        : std_logic ;  
  
	signal laser_trg_req  : std_logic ;
	signal laser_trg_req_p0 : std_logic ; -- 261214
	signal test_slot_p0     : std_logic ; -- 261214
	signal test_status    : std_logic_vector(31 downto 0) ;  	
	signal test_lpbk_sig 	 : std_logic ;
	signal add_rsv_sht_trg_i_shft  : std_logic_vector(9 downto 0) ;  
	signal add_rsv_sht_trg_i	 : std_logic ;
	signal intv_80ms_cnt        : std_logic_vector(23 downto 0) ;  
	signal hz_cnt 					: std_logic_vector(3 downto 0) ;  
	signal next_hx_start	 : std_logic ;
	signal pulse_again	 : std_logic ;
	signal pls_150_end 	 : std_logic ;
	signal intv_5ms_cnt  : std_logic_vector(19 downto 0) ;  
	signal intv_5ms_end	 : std_logic ;
	signal intv_5ms_end_next_150_st  : std_logic ;

begin

	laser_trg_req <= NIOSREG_GI.test_start_reg_v when NIOSREG_GI.test_slot_ing_reg_v = '1'  else '0';
	-- 261214 timing fix: P0-domain copy for the P0 counters (start synchronized to P0)
	sync_slot : entity work.sync_bit port map(CLK=>BND_TEST_GI.pll_37_5m_p0_clk, RST_N=>BND_TEST_GI.rst_p0_n,
	  D=>NIOSREG_GI.test_slot_ing_reg_v, Q=>test_slot_p0);
	laser_trg_req_p0 <= BND_TEST_GI.test_start_p0 and test_slot_p0;
	
	process(laser_trg_req, CLK_GI.main) 
	begin
		if laser_trg_req = '1' or pulse_again = '1' or intv_5ms_end_next_150_st = '1' or next_hx_start = '1' then -- or clr_test_st = '1' next_hx_start
			add_rsv_sht_trg_i_shft	<= (others => '0') ;
		elsif CLK_GI.main'event and CLK_GI.main = '1' then
			add_rsv_sht_trg_i_shft(0) <= '1';
			add_rsv_sht_trg_i_shft(9 downto 1) <= add_rsv_sht_trg_i_shft(8 downto 0);
		end if;
	end process;	
    add_rsv_sht_trg_i <= add_rsv_sht_trg_i_shft(4) and not(add_rsv_sht_trg_i_shft(9)) ; 
    TEST_SIG_GO.rsv_sht_tgr_i <= add_rsv_sht_trg_i when NIOSREG_GI.test_slot_ing_reg_v = '1'  else '0' ;
	
	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk, BND_TEST_GI.pls_test_st) 
	begin		
		if BND_TEST_GI.rst_p0_n = '0' then
			pls_7500_cnt <= 3749 ; 	-- 1usec = 3750 count 
			dpram_wraddress_cnt <= (others => '1') ;	
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
			if BND_TEST_GI.pls_test_st = '1' then 
			    pls_7500_cnt <= 0;
			    dpram_wraddress_cnt <= (others => '0');	
			else
				if pls_7500_cnt < 3749 then 	
					pls_7500_cnt <= pls_7500_cnt + 1;
					dpram_wraddress_cnt <= dpram_wraddress_cnt + '1';
				end if;
			end if;	
		end if;
	end process;

	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk, pls_7500_cnt, bnd_frm_cnt, BND_TEST_GI.bnd_type) 
	begin
		if BND_TEST_GI.test_start_p0 = '1' or next_hx_start = '1' then 
			pls_frm_cnt <= (others => '0') ; 
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
			if BND_TEST_GI.rst_p0_n = '0' then 
				pls_frm_cnt <= X"96";
			else
				if pls_7500_cnt = 3748 then 	-- 1usec = 3750 count		
					if pls_frm_cnt = X"95" then -- 149
						if bnd_frm_cnt < BND_TEST_GI.bnd_type  then
							pls_frm_cnt <= (others => '0') ;
						end if;
					else
							pls_frm_cnt <= pls_frm_cnt + '1';
					end if;
				end if;
			end if;
		end if;
	end process;	

	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk)
	begin
		if BND_TEST_GI.rst_p0_n = '0' then 
			pulse_again <= '0' ;
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
			if pls_7500_cnt = 3748 then 	-- 1usec = 3750 count	
				if pls_frm_cnt < X"95" then -- h95 = d149
					pulse_again <= '1' ;
				else
					pulse_again <= '0' ;
				end if;
			else
				pulse_again <= '0' ;
			end if;
		end if;
	end process;	

	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk, pls_7500_cnt, pls_frm_cnt)
	begin
		if BND_TEST_GI.rst_p0_n = '0' then
			pls_150_end <= '0' ;
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
			if pls_7500_cnt = 3748 then 	-- 1usec = 3750 count	
				if pls_frm_cnt = X"95" then -- 149
					pls_150_end <= '1' ;
				end if;
			else
				pls_150_end <= '0' ;
			end if;
		end if;
	end process;
		
	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk, pls_7500_cnt, laser_trg_req_p0, bnd_frm_cnt, BND_TEST_GI.bnd_type)
	begin
		if laser_trg_req_p0 = '1' or next_hx_start = '1' then 
			bnd_frm_cnt <= (others => '0') ;
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
			if BND_TEST_GI.rst_p0_n = '0' then
				bnd_frm_cnt <= (others => '1') ;
			else
				if pls_7500_cnt = 3748 then 	-- 1usec = 3750 count
					if pls_frm_cnt = X"95" then -- 149
						if bnd_frm_cnt < BND_TEST_GI.bnd_type  then
							bnd_frm_cnt <= bnd_frm_cnt + '1' ;
						end if;
					end if;
				end if;
			end if;
		end if;
	end process;		
	
	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk, pls_7500_cnt, bnd_frm_cnt, laser_trg_req_p0, BND_TEST_GI.bnd_type)
	begin
		if BND_TEST_GI.rst_p0_n = '0' or laser_trg_req_p0 = '1' then
			bnd_test_end <= '0' ;
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
			if pls_7500_cnt = 3748 then 	-- 1usec = 3750 count
				if pls_frm_cnt = X"95" then -- 149
					if bnd_frm_cnt = (BND_TEST_GI.bnd_type - '1')  then
						bnd_test_end <= '1' ;
					end if;
				end if;
			else
				bnd_test_end <= '0' ;
			end if;
		end if;
	end process;

-- interval 5 msec between 150 pulse	 : 26.667 nsec clock 187,500 count hex 2DC6C
	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk)
	begin
		if BND_TEST_GI.rst_p0_n = '0' or BND_TEST_GI.pls_test_st = '1' then
			intv_5ms_cnt <= X"2DC6B" ;
--			intv_5ms_cnt <= X"E4E1B" ;
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
--			if pls_150_end = '1' and intv_5ms_cnt = X"E4E1B" then 
			if pls_150_end = '1' and intv_5ms_cnt = X"2DC6B" then 
				intv_5ms_cnt <= (others => '0') ;
			else 
--				if intv_5ms_cnt /= X"E4E1B" then 
				if intv_5ms_cnt /= X"2DC6B" then 
					intv_5ms_cnt <= intv_5ms_cnt + '1';
				end if;
			end if;			
		end if;
	end process;
	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk)
	begin
		if BND_TEST_GI.rst_p0_n = '0' or BND_TEST_GI.pls_test_st = '1' then
			intv_5ms_end <= '0';
			intv_5ms_end_next_150_st <= '0' ;
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
			if intv_5ms_cnt = X"2DC6A" then 
--			if intv_5ms_cnt = X"E4E1A" then 
				intv_5ms_end <= '1'; 
				if bnd_frm_cnt < BND_TEST_GI.bnd_type then
					intv_5ms_end_next_150_st <= '1' ;
				end if;				
			else 
				intv_5ms_end <= '0';
				intv_5ms_end_next_150_st <= '0' ;
			end if;			
		end if;
	end process;
	
	TEST_SIG_GO.test_status <= hz_cnt & bnd_frm_cnt & pls_frm_cnt & X"0" & dpram_wraddress_cnt; 
	TEST_SIG_GO.test_lpbk_sig <= '0' ; -- not used
			
-- interval 100 msec	 : 26.667 nsec clock 3,750,000 count hex 165A0BC0
	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk)
	begin
		if BND_TEST_GI.rst_p0_n = '0' or BND_TEST_GI.test_start_p0 = '1' then
			intv_80ms_cnt	<= X"2DC6C0" ;
			hz_cnt <= "0000";
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
			if intv_80ms_cnt = X"2DC6C0" then
				if bnd_test_end = '1' then 
					intv_80ms_cnt <= (others => '0') ;
					hz_cnt <= hz_cnt + '1'; -- increase when interval time start
				end if;
			else 
				intv_80ms_cnt <= intv_80ms_cnt + '1';
			end if;			
		end if;
	end process;
	
	process(BND_TEST_GI.rst_p0_n, BND_TEST_GI.pll_37_5m_p0_clk)
	begin
		if BND_TEST_GI.rst_p0_n = '0' then
			 next_hx_start <= '0';
		elsif BND_TEST_GI.pll_37_5m_p0_clk'event and BND_TEST_GI.pll_37_5m_p0_clk = '1' then
			if intv_80ms_cnt = X"2DC6BF" then 
				if hz_cnt /= BND_TEST_GI.again_hz_type then 
					next_hx_start <= '1';
				end if;
			else					
				next_hx_start <= '0';				
			end if;			
		end if;
	end process;	
	
------------------------------------------------------------------------------------------------------------

  TEST_O(0) <= '0'; 
  TEST_O(1) <= '0'; 
  TEST_O(2) <= '0'; 
  TEST_O(3) <= '0'; 
    
end behave ;
