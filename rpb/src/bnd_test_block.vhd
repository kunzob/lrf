--  Loopback Count Test block
library ieee ; 
use ieee.std_logic_1164.all ;
use ieee.std_logic_arith.all ;  
use ieee.std_logic_unsigned.all ;  
use ieee.numeric_std.all;
use work.pkg_rpb.all;  
        
entity BND_TEST_block is      
port(
  RSTn_I      : in  std_logic ;
  
  CLK_GI      : in  CLK_form ;
  NIOSREG_GI  : in  NIOSREG_Form ;
  BND_TEST_GO : out  BND_TEST_Form ;
  SND_STOP_NE_ADC_MP572_O     : in  std_logic ;  
--  F_ADC_MP572_LE_I     : out  std_logic ;   
  RSV_SHT_TRG_I  : in  std_logic ;  
  F_SHOT_TRG     : out  std_logic ;  
  TEST_O      : out  std_logic_vector(3 downto 0)      
);
end BND_TEST_block ;

architecture behave of BND_TEST_block is

  signal lsr_trg_point           : std_logic_vector(3 downto 0)  ; 
  
  signal bnd_test_st      : std_logic ; 
  
  signal pls_test_st        : std_logic ; 
  signal pls_test_st_0        : std_logic ; 
  signal pls_test_st_90        : std_logic ; 
  signal pls_test_st_180        : std_logic ; 
  signal pls_test_st_270        : std_logic ; 
  signal pls_test_st_in        : std_logic ; 
  
  signal bnd_type    	: std_logic_vector(3 downto 0) ;  -- a, 5, 1 -- 3 kinds -- how many of 150 pulse 
  signal again_hz_type	: std_logic_vector(3 downto 0) ;  -- a, 5, 3, 1 -- hz -- how many of send bundle(pulse groups) 
  signal cnt_sng_type	: std_logic ; -- cnt_sig_type; '1' continuous '0' single
  
  signal pls_7500_cnt			: integer range 0 to 4000 ;
  signal pls_2p_7500_cnt	    : integer range 0 to 4000 ;
  signal one_pulse_test_end 	: std_logic;
  
  signal pls_frm_cnt    : std_logic_vector(7 downto 0) ;  -- 0~149 (150), 0~0x95
  signal pls_150_end 	 : std_logic ;  
  signal bnd_frm_cnt    : std_logic_vector(3 downto 0) ;  -- 1, 5, a
  
  signal bnd_test_end        : std_logic ;  
  signal intv_80ms_cnt    : std_logic_vector(23 downto 0) ;  -- 0~4095 ( 80msec/20nsec = 4000 )
  signal pls_80ms_test_time    : std_logic ;   
  signal hz_cnt 					: std_logic_vector(3 downto 0) ;      
  signal next_hz_start	 : std_logic ;  

  signal intv_5ms_cnt  : std_logic_vector(19 downto 0) ;  

  signal intv_5ms_trs : std_logic ;
  signal intv_5ms_dpram_trs : std_logic ;

  component pll_75m is
	port (
		refclk   : in  std_logic := '0'; --  refclk.clk  -- 50MHz
		rst      : in  std_logic := '0'; --   reset.reset
		outclk_0 : out std_logic;        -- outclk0.clk  -- 0 degree
		locked   : out std_logic         --  locked.export
	);
   end component;

--   component pll_75m_4p is
--	port (
--		refclk   : in  std_logic := '0'; --  refclk.clk  -- 50MHz
--		rst      : in  std_logic := '0'; --   reset.reset
--		outclk_0 : out std_logic;        -- outclk0.clk  -- 0 degree
--		outclk_1 : out std_logic;        -- outclk1.clk  -- 90 degree
--		outclk_2 : out std_logic;        -- outclk0.clk  -- 180 degree
--		outclk_3 : out std_logic;        -- outclk1.clk  -- 270 degree
--		locked   : out std_logic         --  locked.export
--	);
--   end component;

  
  component pll_150m is
	port (
		refclk   : in  std_logic := '0'; --  refclk.clk  -- 50MHz
		rst      : in  std_logic := '0'; --   reset.reset
		outclk_0 : out std_logic;        -- outclk0.clk  -- 0 degree
		locked   : out std_logic         --  locked.export
	);
   end component;
  signal loopback_sig        : std_logic ; 
  
  component dpram_a12d64_2p is  
  port(
		aclr_a		: IN STD_LOGIC  := '0';
		aclr_b		: IN STD_LOGIC  := '0';
		address_a		: IN STD_LOGIC_VECTOR (11 DOWNTO 0);
		address_b		: IN STD_LOGIC_VECTOR (11 DOWNTO 0);
		clock_a		: IN STD_LOGIC  := '1';
		clock_b		: IN STD_LOGIC  := '1';
		data_a		: IN STD_LOGIC_VECTOR (63 DOWNTO 0);
		data_b		: IN STD_LOGIC_VECTOR (63 DOWNTO 0);
		rden_a		: IN STD_LOGIC  := '1';
		rden_b		: IN STD_LOGIC  := '1';
		wren_a		: IN STD_LOGIC  := '0';
		wren_b		: IN STD_LOGIC  := '0';
		q_a		: OUT STD_LOGIC_VECTOR (63 DOWNTO 0);
		q_b		: OUT STD_LOGIC_VECTOR (63 DOWNTO 0)
	);
  end component ;
  
  signal pll_75m_clk         : std_logic ;      
  signal pll_75m_reset          : std_logic ;
  signal pll_75m_locked         : std_logic ;     
--  signal pll_75_clkn         : std_logic ;     
--  signal pll_75m_d_clk           : std_logic ;    
--  signal pll_75m_d_clkn           : std_logic ;  
--
--  signal pll_75m_4p_reset          : std_logic ;
--  signal pll_75m_4p_locked         : std_logic ;     

  signal pll_150m_reset       : std_logic ; 
  signal pll_150m_clk         : std_logic ;  
  signal pll_150m_locked      : std_logic ;    

  signal pll_37_5m_p0_clk         : std_logic ; 
  signal pll_37_5m_p90_clk         : std_logic ; 
  signal pll_37_5m_p180_clk         : std_logic ; 
  signal pll_37_5m_p270_clk         : std_logic ;  
		  
  signal lsr_lpbk_p0_d      : std_logic_vector(3 downto 0)  ; 
  signal lsr_lpbk_p90_d      : std_logic_vector(3 downto 0)  ; 
  signal lsr_lpbk_p180_d      : std_logic_vector(3 downto 0)  ; 
  signal lsr_lpbk_p270_d      : std_logic_vector(3 downto 0)  ; 

  signal lsr_lpbk_p0_s      : std_logic_vector(3 downto 0)  ; 
  signal lsr_lpbk_p90_s      : std_logic_vector(3 downto 0)  ; 
  signal lsr_lpbk_p180_s      : std_logic_vector(3 downto 0)  ; 
  signal lsr_lpbk_p270_s      : std_logic_vector(3 downto 0)  ; 
  
  signal pls_point_cnt    : std_logic_vector(12 downto 0) ; -- 75MHz -- 0~14,999 (15000), 0~0x3a97
  signal pls_bk_sft_data    : std_logic_vector(14999 downto 0) ;   

    signal loopback_cnt       : std_logic_vector(15 downto 0) ;
    signal detect_zone        : std_logic;    
    signal dpram_wraddress_cnt    : std_logic_vector(12 downto 0) ;  -- 2^13 0~8192
    signal dpram_2p_wraddress_cnt    : std_logic_vector(12 downto 0) ;  -- 2^13 0~8192
    signal dpram_wraddress    : std_logic_vector(8 downto 0) ;    -- 2^9 0~512 (15,000 / 32 = 468.75)
    signal dpram_bnd0_rden    : std_logic;  
	
    signal pls_lpbk_end       : std_logic;   
	signal lsr_trg_in_dtm_b8  : std_logic_vector(7 downto 0) ;    
	signal lsr_trg_in_dtl_2b  : std_logic_vector(1 downto 0) ; 	
	signal lsr_lpbk_dtl_4b    : std_logic_vector(3 downto 0) ;  
	signal laser_trg_req  : std_logic ;
	signal test_status    : std_logic_vector(31 downto 0) ;  
	signal rsv_sht_trg_in_d : std_logic_vector(3 downto 0) ;  
	signal rsv_sht_trg_in_det : std_logic ;
	signal snd_stop_ne_adc_mp572_d    : std_logic_vector(3 downto 0) ; 
	signal snd_stop_ne_adc_mp572_det : std_logic ;
	signal f_shot_trg_req     : std_logic ;

	signal lsr_trg_p0	 : std_logic ;
	signal lsr_trg_p90	 : std_logic ;
	signal lsr_trg_p180	 : std_logic ;
	signal lsr_trg_p270	 : std_logic ;
	signal lsr_trg_p0_in	 : std_logic ;
	signal lsr_trg_p90_in	 : std_logic ;
	signal lsr_trg_p180_in	 : std_logic ;
	signal lsr_trg_p270_in	 : std_logic ;
	signal lsr_trg_p0_in2	 : std_logic ;
	signal lsr_trg_p90_in2	 : std_logic ;
	signal lsr_trg_p180_in2	 : std_logic ;
	signal lsr_trg_p270_in2	 : std_logic ;
	signal lsr_trg_p0_d	 : std_logic ;
	signal lsr_trg_p90_d	 : std_logic ;
	signal lsr_trg_p180_d	 : std_logic ;
	signal lsr_trg_p270_d	 : std_logic ;
	
	signal loopback_sig_0_d 	 : std_logic ;	
	signal loopback_sig_90_d 	 : std_logic ;	
	signal loopback_sig_180_d 	 : std_logic ;
	signal loopback_sig_270_d 	 : std_logic ;

	signal loopback_sig_0_d2_det_sel    : std_logic ;	
	signal loopback_sig_90_d2_det_sel   : std_logic ;	
	signal loopback_sig_180_d2_det_sel  : std_logic ;	
	signal loopback_sig_270_d2_det_sel  : std_logic ;	
	
	signal loopback_sig_0_d3_det_sel    : std_logic ;	
	signal loopback_sig_90_d3_det_sel   : std_logic ;	
	signal loopback_sig_180_d3_det_sel  : std_logic ;	
	signal loopback_sig_270_d3_det_sel  : std_logic ;	

	signal loopback_sig_375_0_d      : std_logic ;
	signal loopback_sig_375_0_d2     : std_logic ;
	signal loopback_sig_375_90_d     : std_logic ;
	signal loopback_sig_375_90_d2    : std_logic ;
	signal loopback_sig_375_180_d    : std_logic ;
	signal loopback_sig_375_180_d2   : std_logic ;
	signal loopback_sig_375_270_d    : std_logic ;
	signal loopback_sig_375_270_d2   : std_logic ;
	signal loopback_sig_375_90_d3 : std_logic;
	signal loopback_sig_375_180_d3 : std_logic;
	signal loopback_sig_375_270_d3 : std_logic;
	signal shft_reg  : std_logic_vector(6 downto 0) ;  
	signal shft_reg_32  : std_logic_vector(31 downto 0) ;  
	signal shft_reg_16  : std_logic_vector(15 downto 0) ;  
	signal shft_reg_8  : std_logic_vector(7 downto 0) ;  
	
	signal sht_cnt : std_logic_vector(2 downto 0) ;  
	signal test_sig_out   : std_logic ;	
--	signal rsv_pll_37_5m_sel : std_logic_vector(1 downto 0) ;  
-- not used	signal pls_150_time   : std_logic ;	
	
	signal test_sig      : std_logic ;	
	signal test_sig_d    : std_logic ;	
	signal test_sig_st   : std_logic ;		
	
	signal clr_2p_test_st  : std_logic ;	
	signal clr_2p_test_st_d   : std_logic ;	
	signal clr_2p_test_st_d2  : std_logic ;	
	signal clr_2p_test_st_d3  : std_logic ;	
	signal clr_2p_st 	: std_logic ;	
	signal clr_2p_det	: std_logic ;	
	signal pls_7500_2p_clr_cnt  	: integer range 0 to 4000 ;
	signal dpram_wraddress_2p_clr_cnt   : std_logic_vector(11 downto 0) ;  
	signal clr_2p_end : std_logic ;	
	
--	signal spi_w_data 	 : std_logic_vector(31 downto 0) ; 
--	signal spi_start_reg_v  : std_logic;
--	signal spi_using_cnt_v : std_logic;

	----------------------------------------------------------------------------------------------------------
 
	signal pll_37_5m_sel  : std_logic_vector(1 downto 0)  ; 
	signal pll_37_5m_sel_clk  : std_logic ; 
	signal loopback_sig_in	 : std_logic_vector(3 downto 0);  
	signal loopback_sig_in_m	 : std_logic_vector(3 downto 0); 
	signal loopback_sig_in_m2	 : std_logic_vector(3 downto 0); 
	signal loopback_sig_in_m3	 : std_logic_vector(3 downto 0); 
	signal loopback_sig_in_n	 : std_logic_vector(3 downto 0);  
	signal loopback_sig_in_d	 : std_logic_vector(3 downto 0);  
	signal loopback_sig_in_sel : std_logic_vector(5 downto 0);  
--	signal one_pls_15000d4_cnt : std_logic_vector(11 downto 0)  ;  
	signal one_pls_dpram_cnt : std_logic_vector(11 downto 0)  ;  
	signal one_pls_dpram_cnt_end : std_logic ; 
	signal one_pls_dpram_m_cnt : std_logic_vector(11 downto 0)  ; 

	signal ac_dpram_a12d64_wren   : std_logic ; 
	signal     ac_dpram_wr_data_64  		: std_logic_vector(63 downto 0)  ;  
	signal     ac_dpram_rd_data_64  		: std_logic_vector(63 downto 0)  ;   
	signal     ac_dpram_qb_rd_data_64  		: std_logic_vector(63 downto 0)  ;  
	signal ac_dpram_data_sh_d 		: std_logic_vector(63 downto 0)  ;  
	
	signal ac_dpram_rdaddress 	: std_logic_vector(11 downto 0)  ;  
	signal ac_dpram_b_address_buf 	: std_logic_vector(11 downto 0)  ;  	
	
	signal   ac_dpram_wraddress   	: std_logic_vector(11 downto 0)  ;  

	signal one_pls_dpram_w_time : std_logic ; 

	signal   pll_75m_cnt   	: std_logic_vector(1 downto 0)  ;  
	
	signal   lpbk_sig   	: std_logic;		

	signal   lpbk_sig_in   	: std_logic_vector(7 downto 0)  ;  
	signal   lpbk_sig_in_d   	: std_logic_vector(7 downto 0)  ;  
	signal lpbk_sig_test	: std_logic_vector(7 downto 0)  ;  
	signal   lpbk_sig_in_d2   	: std_logic_vector(7 downto 0)  ; 

	signal ac_dpram_nios_wren : std_logic ;		
	signal ac_dpram_nios_wr_data_64 : std_logic_vector(63 downto 0)  ;  
	signal ac_dpram_nios_wraddress : std_logic_vector(11 downto 0)  ;  	
	signal ac_dpram_b_nios_address_buf : std_logic_vector(11 downto 0)  ;  	
	signal ac_dpram_nios_rd_data_64 : std_logic_vector(63 downto 0)  ;  
	signal ac_dpram_b_nios_rd_data_64 : std_logic_vector(63 downto 0)  ;  
	
	signal pls_test_st_s0 : std_logic ;	
	
	signal pls_test_st_d1 : std_logic ;	
	signal pls_test_st_d2 : std_logic ;		
	signal ramping_st_0 : std_logic ;		
	signal ramping_st_1 : std_logic ;		
	signal ramping_st : std_logic ;		

	signal rxm_dac_trg 	: std_logic ;
	signal pll_18_75m_clk 	: std_logic ;
	signal ramping_clk 	: std_logic ;	-- Commented 260922
	signal ramping_cnt : std_logic_vector(15 downto 0);  	
	signal ramping_data : std_logic_vector(15 downto 0)  ;  
--	signal ramping_i_data : std_logic_vector(13 downto 0); -- ADD 260922	
--	signal ramping_q_data : std_logic_vector(13 downto 0); -- ADD 260922	
--	signal ramping_data   : std_logic_vector(13 downto 0);  -- muxed output		
	signal ramping_data_i : std_logic_vector(15 downto 0)  ;  
	signal ramping_data_q : std_logic_vector(15 downto 0)  ;  	
	

    signal sequence_end_pending : std_logic;
    signal total_test_end : std_logic; -- CPU-safe completion after final transfer

  signal transfer_read,transfer_clear:std_logic;
  signal transfer_read_addr,transfer_clear_addr,transfer_commit_addr:std_logic_vector(11 downto 0);
  signal transfer_raw_capture,transfer_filtered_capture:std_logic_vector(63 downto 0);

begin
  transfer_engine: entity work.ram_transfer
  port map(clk=>pll_75m_clk,rst_n=>RSTn_I,request=>intv_5ms_trs,
    raw_i=>ac_dpram_qb_rd_data_64,filtered_i=>ac_dpram_data_sh_d,old_i=>ac_dpram_b_nios_rd_data_64,
    busy=>intv_5ms_dpram_trs,read_en=>transfer_read,clear_we=>transfer_clear,commit_we=>ac_dpram_nios_wren,
    read_addr=>transfer_read_addr,clear_addr=>transfer_clear_addr,commit_addr=>transfer_commit_addr,
    raw_o=>transfer_raw_capture,filtered_o=>transfer_filtered_capture,sum_o=>ac_dpram_nios_wr_data_64);

 -- Passive acquisition diagnostics; no output feeds the acquisition datapath.
 acquisition_diag : entity work.acq_diagnostics
 port map(rst_n=>RSTn_I, cpu_clk=>CLK_GI.main, sample_clk=>pll_37_5m_sel_clk,
 ram_clk=>pll_75m_clk, control=>NIOSREG_GI.diag_control, words=>BND_TEST_GO.diag_words,
 phase=>pll_37_5m_sel, shot=>pls_test_st, m_count=>one_pls_dpram_m_cnt,
 window_on=>one_pls_dpram_w_time, next_samples=>loopback_sig_in_m3,
 ram_we=>ac_dpram_a12d64_wren, ram_addr=>ac_dpram_wraddress,
 samples=>loopback_sig_in_d, ram_old=>ac_dpram_rd_data_64, ram_new=>ac_dpram_wr_data_64,
 transferring=>intv_5ms_dpram_trs, long_we=>ac_dpram_nios_wren,
 long_addr=>ac_dpram_nios_wraddress, transfer_raw=>transfer_raw_capture,
 transfer_filtered=>transfer_filtered_capture,phase_clk=>pll_37_5m_p0_clk,phase_shot=>pls_test_st_0);



------------------------------------------------------------------------------------------------------------

  TEST_O(0) <= '1'; 
  TEST_O(1) <= '1'; 
  TEST_O(2) <= '1'; 
  TEST_O(3) <= '1'; 
  
---------------------------------------------------------------------------------------------------------------------------


--  pll_75m_4p_reset <= (not RSTn_I) ; -- and (not NIOSREG_GI.pwr_save_reg_v);
--  pll_75m_4p_a : pll_75m_4p
--  PORT map(
--    refclk      =>  CLK_GI.main       ,  --: IN STD_LOGIC  := '0';
--    rst         =>  pll_75m_4p_reset  ,  --: IN STD_LOGIC  := '0';
--    outclk_0    =>  pll_75m_clk       ,  --: OUT STD_LOGIC ;
--    outclk_1    =>  pll_75m_d_clk     ,  --: OUT STD_LOGIC ;
--    outclk_2    =>  pll_75m_clkn      ,  --: OUT STD_LOGIC ;
--    outclk_3    =>  pll_75m_d_clkn    ,  --: OUT STD_LOGIC ;
--    locked      =>  pll_75m_4p_locked    --: OUT STD_LOGIC 
--  ); 
  pll_75m_reset <= (not RSTn_I) ; -- and (not NIOSREG_GI.pwr_save_reg_v);
  pll_75m_a : pll_75m
  PORT map(
    refclk      =>  CLK_GI.main       ,  --: IN STD_LOGIC  := '0';
    rst         =>  pll_75m_reset  ,  --: IN STD_LOGIC  := '0';
    outclk_0    =>  pll_75m_clk       ,  --: OUT STD_LOGIC ;
    locked      =>  pll_75m_locked    --: OUT STD_LOGIC 
  ); 
  
  pll_150m_reset <= (not RSTn_I) ; -- and (not NIOSREG_GI.pwr_save_reg_v);
  pll_150m_a : pll_150m
  PORT map(
    refclk      =>  CLK_GI.main     ,  --: IN STD_LOGIC  := '0';
    rst         =>  pll_150m_reset  ,  --: IN STD_LOGIC  := '0';
    outclk_0    =>  pll_150m_clk    ,  --: OUT STD_LOGIC ;
    locked      =>  pll_150m_locked    --: OUT STD_LOGIC 
  ); 
  BND_TEST_GO.pll_150m_clk <= pll_150m_clk;
  BND_TEST_GO.pll_150m_locked <= pll_150m_locked;


	process(pll_75m_clk)
	begin
		if pll_75m_clk'event and pll_75m_clk = '1' then
			pll_37_5m_p0_clk <= not pll_37_5m_p0_clk;
		end if;
	end process;	
	process(pll_37_5m_p0_clk)
	begin
		if pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			pll_18_75m_clk <= not pll_18_75m_clk;
		end if;
	end process;	
	BND_TEST_GO.pll_37_5m_p0_clk <= pll_37_5m_p0_clk;
	BND_TEST_GO.pll_37_5m_p90_clk <= pll_37_5m_p90_clk;
	BND_TEST_GO.pll_37_5m_p180_clk <= pll_37_5m_p180_clk;
	BND_TEST_GO.pll_37_5m_p270_clk <= pll_37_5m_p270_clk;
	BND_TEST_GO.pll_18_75m_clk <= pll_18_75m_clk;
	
	process(pll_75m_clk,pll_37_5m_p0_clk)
	begin
		if pll_75m_clk'event and pll_75m_clk = '0' then
			if pll_37_5m_p0_clk = '1' then
				pll_37_5m_p90_clk <= '1';
			else
				pll_37_5m_p90_clk <= '0';
			end if;
		end if;
	end process;

	pll_37_5m_p180_clk <= not pll_37_5m_p0_clk ;
	pll_37_5m_p270_clk <= not pll_37_5m_p90_clk ;

--	process(pll_75m_clk)
--	begin
--		if pll_75m_clk'event and pll_75m_clk = '0' then
--			pll_37_5m_p90_clk <= pll_37_5m_p0_clk;
--		end if;
--	end process;
--	process(pll_75m_clk)
--	begin
--		if pll_75m_clk'event and pll_75m_clk = '1' then
--			pll_37_5m_p180_clk <= pll_37_5m_p90_clk;
--		end if;
--	end process;	
--	process(pll_75m_clk)
--	begin
--		if pll_75m_clk'event and pll_75m_clk = '0' then
--			pll_37_5m_p270_clk <= pll_37_5m_p180_clk;
--		end if;
--	end process;	
	
	
	bnd_type <= NIOSREG_GI.hz_type_reg_v(3 downto 0); -- bnd_type(3 downto 0); how many of 150 pulse 
	again_hz_type <= NIOSREG_GI.hz_type_reg_v(7 downto 4); -- again_hz_type(3 downto 0); how many of send bundle(pulse groups) 
	cnt_sng_type <= NIOSREG_GI.txm_continus_v; --hz_type_reg_v(8); -- cnt_sig_type; '1' continuous '0' single

	
	BND_TEST_GO.pll_75m_clk <= pll_75m_clk;
	BND_TEST_GO.bnd_type <= bnd_type; -- bnd_type(3 downto 0); how many of 150 pulse 
	BND_TEST_GO.again_hz_type <= again_hz_type; -- again_hz_type(3 downto 0); how many of send bundle(pulse groups) 
	BND_TEST_GO.cnt_sng_type <= cnt_sng_type; -- cnt_sig_type; '1' continuous '0' single

	BND_TEST_GO.test_status <= hz_cnt & bnd_frm_cnt & pls_frm_cnt & X"000" & "00" & pll_37_5m_sel; -- dpram_wraddress_cnt; -- hz_cnt 4bits , bnd_frm_cnt 4bits , pls_frm_cnt 8 bits, dpram_wraddress_cnt 13 bits
	
	bnd_test_st <= NIOSREG_GI.test_start_reg_v; -- 100 nsec  

-- 2p clear
	clr_2p_test_st <= NIOSREG_GI.clr_start_reg_v ; -- 100 nsec  

	process(RSTn_I, pll_37_5m_p0_clk)
	begin
		if RSTn_I = '0' then
			clr_2p_test_st_d <= '0' ;
			clr_2p_test_st_d2 <= '0' ;
			clr_2p_test_st_d3 <= '0' ;
			clr_2p_st <= '0' ;
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			clr_2p_test_st_d <= clr_2p_test_st ;
			clr_2p_test_st_d2 <= clr_2p_test_st_d ;
			clr_2p_test_st_d3 <= clr_2p_test_st_d2 ;
			clr_2p_st <= clr_2p_test_st_d and not(clr_2p_test_st_d2) ;
		end if;
	end process;

	process(RSTn_I, clr_2p_end, pll_37_5m_p0_clk)
	begin
		if RSTn_I = '0' or clr_2p_end = '1' then
			clr_2p_det <= '0';
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if clr_2p_st = '1' then
				clr_2p_det <= '1';
			end if;
		end if;
	end process;	
	
	process(RSTn_I, pll_37_5m_p0_clk, clr_2p_st)
	begin		
		if RSTn_I = '0' then
			pls_7500_2p_clr_cnt <= 3750 ; 	
			dpram_wraddress_2p_clr_cnt <= (others => '1') ;	
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if clr_2p_st = '1' then 
			    pls_7500_2p_clr_cnt <= 0;
			    dpram_wraddress_2p_clr_cnt <= (others => '0');	
			else
				if pls_7500_2p_clr_cnt < 3750 then 	
					pls_7500_2p_clr_cnt <= pls_7500_2p_clr_cnt + 1;
					dpram_wraddress_2p_clr_cnt <= dpram_wraddress_2p_clr_cnt + '1';
				end if;
			end if;	
		end if;
	end process;	
	
	process(RSTn_I, pll_37_5m_p0_clk, pls_7500_2p_clr_cnt)
	begin
		if RSTn_I = '0' then
			clr_2p_end <= '0' ;
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
--			if pls_7500_2p_clr_cnt = 3700 then 	
			if pls_7500_2p_clr_cnt = 3749 then 	
				clr_2p_end <= '1' ;
			else
				clr_2p_end <= '0' ;
			end if;
		end if;
	end process;
	
--
    laser_trg_req <= bnd_test_st ;
	
    F_SHOT_TRG <= not laser_trg_req;
	BND_TEST_GO.f_shot_trg_req <= not laser_trg_req;
	

--
	process(RSTn_I, pll_37_5m_p0_clk, pls_test_st, NIOSREG_GI.txm_stop_v)
	begin		
		if RSTn_I = '0' or NIOSREG_GI.txm_stop_v = '1' then
--0502 imsi			pls_7500_cnt <= 3741 ; 	-- 1usec = 3750 count -- 3800	= 7600/2
			pls_7500_cnt <= 3731 ; 	-- 1usec = 3750 count -- 3800	= 7600/2
			dpram_wraddress_cnt <= (others => '1') ;	-- 12~0  -- 2^13 0~8192		/ 2800 -- 1db0
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if pls_test_st = '1' then 
			    pls_7500_cnt <= 0;
			    dpram_wraddress_cnt <= (others => '0');	
			else
--0502 imsi				if pls_7500_cnt < 3741 then 	-- 1usec = 3750 count
				if pls_7500_cnt < 3731 then 	-- 1usec = 3750 count
					pls_7500_cnt <= pls_7500_cnt + 1;
					dpram_wraddress_cnt <= dpram_wraddress_cnt + '1';
				end if;
			end if;	
		end if;
	end process;
	
-- bundles(150 pulse) counting	

	process(RSTn_I, pll_37_5m_p0_clk, pls_7500_cnt, bnd_frm_cnt, bnd_type, NIOSREG_GI.txm_stop_v)
	begin
		if bnd_test_st = '1' or next_hz_start = '1'  then
			pls_frm_cnt <= (others => '0') ; 
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if RSTn_I = '0' or NIOSREG_GI.txm_stop_v = '1' then 
-- 0502 imsi & test				pls_frm_cnt <= X"96";
				pls_frm_cnt <= X"95";
			else
--0502 imsi				if pls_7500_cnt = 3741 and pls_test_st = '1' then 	-- 1usec = 3750 count	-- 3800	= 7600/2		
				if pls_7500_cnt = 3731 and pls_test_st = '1' then 	-- 1usec = 3750 count	-- 3800	= 7600/2		
					if pls_frm_cnt = X"95" then -- 149
						if bnd_frm_cnt < bnd_type  then
							pls_frm_cnt <= (others => '0') ;
						end if;
					else
						pls_frm_cnt <= pls_frm_cnt + '1';
					end if;
				end if;
			end if;
		end if;
	end process;

-- 150 pulse(1 bundle) end point	
	process(RSTn_I, pll_37_5m_p0_clk, pls_7500_cnt, pls_frm_cnt)
	begin
		if RSTn_I = '0' then
			pls_150_end <= '0' ;
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
--0502 imsi			if pls_7500_cnt = 3739 then 	-- 1usec = 3750 count 	-- 3800	= 7600/2
			if pls_7500_cnt = 3729 then 	-- 1usec = 3750 count 	-- 3800	= 7600/2
				if pls_frm_cnt = X"95" then -- 149
					pls_150_end <= '1' ;
				end if;
			else
				pls_150_end <= '0' ;
			end if;
		end if;
	end process;

--not used	process(RSTn_I, pls_150_end, pll_37_5m_p0_clk, pls_7500_cnt, pls_frm_cnt)
--not used	begin
--not used		if RSTn_I = '0' or pls_150_end = '1' then
--not used			pls_150_time <= '0' ;
--not used		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
--not used			if pls_frm_cnt = X"95" then 	-- 1usec = 3750 count 	-- 3800	= 7600/2
--not used				if pls_7500_cnt = 0 then -- 149
--not used					pls_150_time <= '1' ;
--not used				end if;
--not used			end if;
--not used		end if;
--not used	end process;


-- bundles(150 pulse) counting		

	process(RSTn_I, pll_37_5m_p0_clk, pls_7500_cnt, bnd_frm_cnt, bnd_type, NIOSREG_GI.txm_stop_v)
	begin
		if bnd_test_st = '1' or next_hz_start = '1' then 
			bnd_frm_cnt <= (others => '0') ;
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if RSTn_I = '0' or NIOSREG_GI.txm_stop_v = '1' then 
				bnd_frm_cnt <= (others => '1') ;
			else
--0502 imsi				if pls_7500_cnt = 3741 and pls_test_st = '1' then 	-- 1usec = 3750 count	-- = 7600/2	
				if pls_7500_cnt = 3731 and pls_test_st = '1' then 	-- 1usec = 3750 count	-- = 7600/2	
					if pls_frm_cnt = X"95" then -- 149
						if bnd_frm_cnt < bnd_type  then
							bnd_frm_cnt <= bnd_frm_cnt + '1' ;
						end if;
					end if;
				end if;
			end if;
		end if;
	end process;	
	

	
-- bundles(150 pulse) end point		
	process(RSTn_I, pll_37_5m_p0_clk, pls_7500_cnt, bnd_frm_cnt, bnd_type)
	begin
		if RSTn_I = '0' or bnd_test_st = '1' then
			bnd_test_end <= '0' ;
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
--0502 imsi			if pls_7500_cnt = 3740 then 	-- 1usec = 3750 count	-- 3800 = 7600/2	
			if pls_7500_cnt = 3730 then 	-- 1usec = 3750 count	-- 3800 = 7600/2	
				if pls_frm_cnt = X"95" then -- 149
					if bnd_frm_cnt = (bnd_type - '1')  then
						bnd_test_end <= '1' ;
					end if;
				end if;
			else
				bnd_test_end <= '0' ;
			end if;
		end if;
	end process;
	
	process(RSTn_I, pll_37_5m_p0_clk)
	begin
		if RSTn_I = '0'  then 
			intv_5ms_cnt <= X"2DC6B" ;
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if intv_5ms_cnt = X"2DC6B" then    -- before 5msec X"E4D00" 50msec
				if pls_150_end = '1' then 
					intv_5ms_cnt <= (others => '0') ;
				end if;
			else 
					intv_5ms_cnt <= intv_5ms_cnt + '1';
			end if;			
		end if;
	end process;
	
	process(RSTn_I, NIOSREG_GI.test_start_reg_v, NIOSREG_GI.txm_stop_v, bnd_test_end, pll_37_5m_p0_clk)
	begin
		if RSTn_I = '0' or NIOSREG_GI.test_start_reg_v = '1' or NIOSREG_GI.txm_stop_v = '1' then 
			intv_80ms_cnt	<=  X"2DC6C0" ; -- 80msec -- 37,500,000 hz/ 12.5 hz = 3,000,000=2DC6C0
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if intv_80ms_cnt = X"2DC6C0" then -- 80msec
				if bnd_test_end = '1' then 
					intv_80ms_cnt <= (others => '0') ;
				end if;
			else 
				intv_80ms_cnt <= intv_80ms_cnt + '1';
			end if;
		end if;
	end process;
	process(RSTn_I, pll_37_5m_p0_clk, intv_80ms_cnt)
	begin		
		if RSTn_I = '0' or NIOSREG_GI.pls_80ms_test_done = '1' or NIOSREG_GI.pls_80ms_test_mask = '1' then
			pls_80ms_test_time <= '0' ;	
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if intv_80ms_cnt = X"0000" then 
			    pls_80ms_test_time <= '1' ;	
			elsif intv_80ms_cnt = X"2DC6BF" then 
				pls_80ms_test_time <= '0' ;	
			end if;	
		end if;
	end process;

	
	process(RSTn_I, NIOSREG_GI.test_start_reg_v, NIOSREG_GI.txm_stop_v, bnd_test_end, pll_37_5m_p0_clk)
	begin
		if RSTn_I = '0' or NIOSREG_GI.test_start_reg_v = '1' or NIOSREG_GI.txm_stop_v = '1' then
			hz_cnt <= "0000";
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if intv_80ms_cnt = X"2DC6C0" then -- 80msec
				if bnd_test_end = '1' then 
					hz_cnt <= hz_cnt + '1'; -- increase when interval time start
				end if;
			end if;
		end if;
	end process;
	
    BND_TEST_GO.pls_80ms_test_time <= pls_80ms_test_time;
    BND_TEST_GO.hz_cnt <= hz_cnt;

-- add new next_hz	
	process(RSTn_I, NIOSREG_GI.txm_stop_v, pll_37_5m_p0_clk)
	begin
		if RSTn_I = '0' or NIOSREG_GI.txm_stop_v = '1' then
			 next_hz_start <= '0';
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if intv_80ms_cnt = X"2DC6BF" then 
				if hz_cnt /= again_hz_type or NIOSREG_GI.txm_continus_v = '1' then 
					next_hz_start <= '1';
				end if;
			else					
				next_hz_start <= '0';				
			end if;			
		end if;
	end process;
	
-- 261022 change
	process(RSTn_I, NIOSREG_GI.test_start_reg_v, NIOSREG_GI.txm_stop_v, bnd_test_end, pll_37_5m_p0_clk)
	begin
	if RSTn_I = '0' or NIOSREG_GI.test_start_reg_v = '1' then
		sequence_end_pending <= '0';
	elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
		if intv_80ms_cnt = X"000001" then -- 80msec
			if hz_cnt = again_hz_type then 
				sequence_end_pending <= '1';
			end if; 
		end if;
	end if;
	end process;
    completion_guard : entity work.acq_completion_guard
    port map(rst_n_i=>RSTn_I, test_start_i=>NIOSREG_GI.test_start_reg_v,
      ram_clk_i=>pll_75m_clk, cpu_clk_i=>CLK_GI.main,
      sequence_end_i=>sequence_end_pending, transfer_active_i=>intv_5ms_dpram_trs,
      write_enable_i=>ac_dpram_nios_wren, legacy_mode_i=>NIOSREG_GI.completion_legacy_mode,
      complete_o=>total_test_end);
    BND_TEST_GO.total_test_end <= total_test_end;

-- interval 100 msec	 : 26.667 nsec clock 3,750,000 count hex 165A0BC0
	
	process(RSTn_I, pll_37_5m_p0_clk, pls_7500_cnt, bnd_frm_cnt, bnd_type)
	begin
		if RSTn_I = '0' then
			one_pulse_test_end <= '0' ;
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if pls_7500_cnt = 3740 then 	-- 1usec = 3750 count		
				one_pulse_test_end <= '1' ;
			else
				one_pulse_test_end <= '0' ;
			end if;
		end if;
	end process;

--
	process(RSTn_I, pll_37_5m_p0_clk)
	begin
		if RSTn_I = '0' then
			lsr_trg_p0	<= '0' ;
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			lsr_trg_p0 <= RSV_SHT_TRG_I ; 
		end if;
	end process;

	process(RSTn_I, pll_37_5m_p90_clk)
	begin
		if RSTn_I = '0' then
			lsr_trg_p90	<= '0' ;
		elsif pll_37_5m_p90_clk'event and pll_37_5m_p90_clk = '1' then
			lsr_trg_p90 <= RSV_SHT_TRG_I ; 
		end if;
	end process;
	
	process(RSTn_I, pll_37_5m_p180_clk)
	begin
		if RSTn_I = '0' then
			lsr_trg_p180	<= '0' ;
			lsr_trg_p180_d	<= '0' ;
		elsif pll_37_5m_p180_clk'event and pll_37_5m_p180_clk = '1' then
			lsr_trg_p180 <= RSV_SHT_TRG_I ; 
			lsr_trg_p180_d <= lsr_trg_p180 ; 
		end if;
	end process;

	process(RSTn_I, pll_37_5m_p270_clk)
	begin
		if RSTn_I = '0' then
			lsr_trg_p270	<= '0' ;
			lsr_trg_p270_d	<= '0' ;
		elsif pll_37_5m_p270_clk'event and pll_37_5m_p270_clk = '1' then
			lsr_trg_p270 <= RSV_SHT_TRG_I ; 
			lsr_trg_p270_d <= lsr_trg_p270 ; 
		end if;
	end process;
	
------

	process(RSTn_I, pll_37_5m_p0_clk, lsr_trg_p0, lsr_trg_p90, lsr_trg_p180, lsr_trg_p270)
	begin
		if RSTn_I = '0' then
			lsr_trg_point <= (others => '0') ;
			pll_37_5m_sel <= (others => '0') ;
            pls_test_st_0 <= '0';
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if (lsr_trg_p270_d = '0') and (lsr_trg_p0 = '1') and (lsr_trg_p90 = '1') and (lsr_trg_p180 = '1') and (lsr_trg_p270 = '1') then
				   lsr_trg_point <= "1111";		
				   pll_37_5m_sel <= "00";
                   pls_test_st_0 <= '1';							   
			elsif (lsr_trg_p270_d = '0') and (lsr_trg_p0 = '0') and (lsr_trg_p90 = '1') and (lsr_trg_p180 = '1') and (lsr_trg_p270 = '1') then
				   lsr_trg_point	<= "0111";
					pll_37_5m_sel <= "01";		
                   pls_test_st_0 <= '1';					
			elsif (lsr_trg_p270_d = '0') and (lsr_trg_p0 = '0') and (lsr_trg_p90 = '0') and (lsr_trg_p180 = '1') and (lsr_trg_p270 = '1') then
				   lsr_trg_point <= "0011";		
					pll_37_5m_sel <= "10";	
                   pls_test_st_0 <= '1';							   
			elsif (lsr_trg_p270_d = '0') and (lsr_trg_p0 = '0') and (lsr_trg_p90 = '0') and (lsr_trg_p180 = '0') and (lsr_trg_p270 = '1') then
				   lsr_trg_point	<= "0001";	
					pll_37_5m_sel <= "11";	
                   pls_test_st_0 <= '1';					
			else
                   pls_test_st_0 <= '0';						   
			end if;			
		end if;
	end process;
	process(pll_37_5m_p90_clk)
	begin
		if pll_37_5m_p90_clk'event and pll_37_5m_p90_clk = '1' then
            pls_test_st_90 <= pls_test_st_0;							
		end if;
	end process;
	process(pll_37_5m_p180_clk)
	begin
		if pll_37_5m_p180_clk'event and pll_37_5m_p180_clk = '1' then
            pls_test_st_180 <= pls_test_st_0;							
		end if;
	end process;
	process(pll_37_5m_p270_clk)
	begin
		if pll_37_5m_p270_clk'event and pll_37_5m_p270_clk = '1' then
            pls_test_st_270 <= pls_test_st_0;							
		end if;
	end process;
--	process(rsv_pll_37_5m_sel)
--	begin
--		if rsv_pll_37_5m_sel = "00" then
--            pls_test_st_in <= pls_test_st_0;							
--		elsif rsv_pll_37_5m_sel = "01" then
--            pls_test_st_in <= pls_test_st_90;							
--		elsif rsv_pll_37_5m_sel = "10" then
--            pls_test_st_in <= pls_test_st_180;							
--		else
--            pls_test_st_in <= pls_test_st_270;							
--		end if;
--	end process;
	process(pll_37_5m_sel)
	begin
		if pll_37_5m_sel = "00" then
            pls_test_st_in <= pls_test_st_0;							
		elsif pll_37_5m_sel = "01" then
            pls_test_st_in <= pls_test_st_90;							
		elsif pll_37_5m_sel = "10" then
            pls_test_st_in <= pls_test_st_180;							
		else
            pls_test_st_in <= pls_test_st_270;							
		end if;
	end process;

	process(RSTn_I, pll_37_5m_sel_clk)
	begin
		if RSTn_I = '0' then
            pls_test_st_d1 <= '0';	
            pls_test_st_d2 <= '0';	
		elsif pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
            pls_test_st_d1 <= pls_test_st_in;	
            pls_test_st_d2 <= pls_test_st_d1;											
		end if;
	end process;
	process(RSTn_I, pll_37_5m_sel_clk)
	begin
		if RSTn_I = '0' then
            pls_test_st_s0 <= '0';			
		elsif pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
            pls_test_st_s0 <= pls_test_st_d2;	-- 0m offset					
		end if;
	end process;
	pls_test_st <= pls_test_st_s0;	 -- default 3 delay for matching
	
    BND_TEST_GO.lsr_trg_point <= lsr_trg_point;
    BND_TEST_GO.pls_test_st <= pls_test_st; -- add new

--	rsv_pll_37_5m_sel <= NIOSREG_GI.test_phase_reg_v when NIOSREG_GI.test_slot_ing_reg_v = '1'  else pll_37_5m_sel ;

-- laser loopback detection 	

    loopback_sig <= SND_STOP_NE_ADC_MP572_O; -- F_ADC_MP572_LE_I; 

	process(RSTn_I, pll_37_5m_p0_clk) 
	begin
		if RSTn_I = '0' then
			loopback_sig_0_d <= '0';
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			loopback_sig_0_d <= loopback_sig; 
		end if;
	end process;
  
	process(RSTn_I, pll_37_5m_p90_clk) 
	begin
		if RSTn_I = '0' then
			loopback_sig_90_d <= '0';
		elsif pll_37_5m_p90_clk'event and pll_37_5m_p90_clk = '1' then
			loopback_sig_90_d <= loopback_sig ;
		end if;
	end process;
	
	process(RSTn_I, pll_37_5m_p180_clk) 
	begin
		if RSTn_I = '0' then
			loopback_sig_180_d <= '0';
		elsif pll_37_5m_p180_clk'event and pll_37_5m_p180_clk = '1' then
			loopback_sig_180_d <= loopback_sig;
		end if;
	end process;
	
	process(RSTn_I, pll_37_5m_p270_clk) 
	begin
		if RSTn_I = '0' then
			loopback_sig_270_d <= '0';
		elsif pll_37_5m_p270_clk'event and pll_37_5m_p270_clk = '1' then
			loopback_sig_270_d <= loopback_sig ;
		end if;
	end process;

	process(RSTn_I, pll_37_5m_sel_clk ) 
	begin
		if RSTn_I = '0' then
			test_sig <= '0';
		elsif pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then 
--			if one_pls_15000d4_cnt = X"0100" then -- test default X"0006"
			if one_pls_dpram_m_cnt = X"0100" then -- test default X"0006"
				test_sig <= '1';
			else
				test_sig <= '0';
			end if;
		end if;
	end process;

	process(RSTn_I, pll_150m_clk) 
	begin
		if RSTn_I = '0' then
			test_sig_d <= '0';
			test_sig_st <= '0';
		elsif pll_150m_clk'event and pll_150m_clk = '1' then				
			test_sig_d <= test_sig;
			test_sig_st <= test_sig and not(test_sig_d);
		end if;
	end process;	

	process(RSTn_I, pll_150m_clk) 
	begin
		if RSTn_I = '0' then
			shft_reg_16 <= (others => '0') ;
		elsif pll_150m_clk'event and pll_150m_clk = '1' then				
			if test_sig_st = '1' then
				shft_reg_16 <= NIOSREG_GI.lpbk_sqc_reg_v(15 downto 0); 
			
				shft_reg_16(15 downto 1) <= shft_reg_16(14 downto 0);
				shft_reg_16(0) <= '0';
			end if;
		end if;
	end process;
	test_sig_out <= shft_reg_16(15);
	BND_TEST_GO.test_sig_out <= test_sig_out;
	
	
	process(RSTn_I, pll_37_5m_p0_clk) 
	begin
		if RSTn_I = '0' then
			loopback_sig_375_0_d    <= '0'; 
			loopback_sig_375_0_d2   <= '0'; 
			loopback_sig_375_90_d   <= '0'; 
			loopback_sig_375_90_d2  <= '0'; 
			loopback_sig_375_180_d  <= '0'; 
			loopback_sig_375_180_d2 <= '0'; 
			loopback_sig_375_270_d  <= '0'; 
			loopback_sig_375_270_d2 <= '0'; 
			loopback_sig_375_90_d3 <= '0';
			loopback_sig_375_180_d3 <= '0';
			loopback_sig_375_270_d3 <= '0';
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			loopback_sig_375_0_d    <= loopback_sig_0_d         ; 
			loopback_sig_375_90_d   <= loopback_sig_90_d        ; 
			loopback_sig_375_180_d  <= loopback_sig_180_d       ; 
			loopback_sig_375_270_d  <= loopback_sig_270_d       ; 			                                                    
			loopback_sig_375_0_d2   <= loopback_sig_375_0_d       ; 
			loopback_sig_375_90_d2  <= loopback_sig_375_90_d      ; 
			loopback_sig_375_180_d2 <= loopback_sig_375_180_d     ; 
			loopback_sig_375_270_d2 <= loopback_sig_375_270_d     ; 						                                                    
			loopback_sig_375_90_d3 <= loopback_sig_375_90_d2;
			loopback_sig_375_180_d3 <= loopback_sig_375_180_d2;
			loopback_sig_375_270_d3 <= loopback_sig_375_270_d2;
			
		end if;
	end process;

-------------------------------------------------------------------------------------
--	process(RSTn_I, pll_37_5m_p0_clk) 
--	begin
--		if RSTn_I = '0' then
--			spi_w_data <= (others => '0') ;
--			spi_start_reg_v <= '0';
--			spi_using_cnt_v <= '0';
--		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then		

-- ad9106
			-- 1 write 37.5MHz 26.7nsec 24 clock need , spi 50MHz 20nsec 32 clock need 640 nsec
			
			
-- [19] : 16C;  X"0030016C"
-- [25] : 2A3;  X"003002A3"
-- [32] : 38C;  X"0030038C"
-- [3E] : 475;  X"00300475"
-- [7C] : 347;  X"002f0347" --dac3
-- [7D] : 5AC;  X"003005AC"
-- [F9] : 219;  X"002f0219" --dac3
-- [FA] : 5FA;  X"003005FA"
-- [FA] : 182;  X"002f0182" --dac3			
			
--			if dpram_wraddress_cnt(11 downto 0) = X"015" then
--				spi_w_data <= X"0030016C";  
--				spi_start_reg_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"019" then -- 19
--				spi_w_data <= X"001d0001";  
--				spi_start_reg_v <= '1';
--				
--			elsif dpram_wraddress_cnt(11 downto 0) = X"021" then
--				spi_w_data <= X"003002A3";  
--				spi_start_reg_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"025" then -- 25
--				spi_w_data <= X"001d0001";  
--				spi_start_reg_v <= '1';
--				
--			elsif dpram_wraddress_cnt(11 downto 0) = X"02F" then
--				spi_w_data <= X"0030038C";  
--				spi_start_reg_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"032" then -- 32
--				spi_w_data <= X"001d0001";  
--				spi_start_reg_v <= '1';
--				
--			elsif dpram_wraddress_cnt(11 downto 0) = X"03A" then
--				spi_w_data <= X"00300475";  
--				spi_start_reg_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"03E" then -- 3e
--				spi_w_data <= X"001d0001";  
--				spi_start_reg_v <= '1';
--				
--			elsif dpram_wraddress_cnt(11 downto 0) = X"075" then 
--				spi_w_data <= X"002f0347";   
--				spi_start_reg_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"079" then 
--				spi_w_data <= X"003005AC";   
--				spi_start_reg_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"07D" then -- 7D
--				spi_w_data <= X"001d0001";  
--				spi_start_reg_v <= '1';
--				
--			elsif dpram_wraddress_cnt(11 downto 0) = X"0F0" then --dac 3 f9
--				spi_w_data <= X"002f0219";  
--				spi_start_reg_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"0F4" then -- F9
--				spi_w_data <= X"001d0001";  
--				spi_start_reg_v <= '1';
--
--			elsif dpram_wraddress_cnt(11 downto 0) = X"0F8" then --dac 2 fa
--				spi_w_data <= X"003005FA";   
--				spi_start_reg_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"0FB" then --dac 2 fa
--				spi_w_data <= X"002f0182";   
--				spi_start_reg_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"0FF" then -- FA
--				spi_w_data <= X"001d0001";  
--				spi_start_reg_v <= '1';
--
--			else
--				spi_start_reg_v <= '0';
--			end if;


--			if dpram_wraddress_cnt(11 downto 0) = X"000" then
--				dac_trgn <= '0' or NIOSREG_GI.rxm_rampping_mask;
--			else
--				dac_trgn <= '1';
--			end if;


--			if dpram_wraddress_cnt(11 downto 0) = X"001" then
--				spi_using_cnt_v <= '1';
--			elsif dpram_wraddress_cnt(11 downto 0) = X"E9C" then
--				spi_using_cnt_v <= '0';
--			end if;
			
--		end if;
--	end process;
		
--  BND_TEST_GO.spi_start_reg_v <= spi_start_reg_v;
--  BND_TEST_GO.spi_if_reg_v <= spi_w_data;
--  BND_TEST_GO.spi_using_cnt_v <= spi_using_cnt_v;
--  BND_TEST_GO.spi_start_reg_v <= spi_start_reg_v;
--  BND_TEST_GO.spi_if_reg_v <= spi_w_data;
--  BND_TEST_GO.spi_using_cnt_v <= spi_using_cnt_v;
  
--			spi_w_data <= (others => '0') ;
--			spi_start_reg_v <= '0';
--			spi_using_cnt_v <= '0';
  
--  BND_TEST_GO.dac_trgn <= dac_trgn;

--before dac	process(RSTn_I, pll_37_5m_p0_clk) 
--before dac	begin
--before dac		if RSTn_I = '0' then
--before dac			spi_w_data <= (others => '0') ;
--before dac			spi_start_reg_v <= '0';
--before dac			spi_using_cnt_v <= '0';
--before dac		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
--before dac		
--before dac		
--before dac-- 1.1			if one_pls_dpram_cnt = X"7CD" then -- 7CF 1999 (2000)
--before dac-- 1.1				spi_w_data <= X"00096148";  -- w 9 6148
--before dac-- 1.1				spi_start_reg_v <= '1';
--before dac-- 1.1			elsif one_pls_dpram_cnt = X"7E5" then -- 7E7 2023
--before dac-- 1.1				spi_w_data <= X"000A0A3E";  -- w A 0A3E  
--before dac-- 1.1				spi_start_reg_v <= '1';
--before dac-- 1.1				
--before dac-- 1.1			elsif one_pls_dpram_cnt = X"BB5" then -- BB7 2999 (3000)
--before dac-- 1.1				spi_w_data <= X"00096E98";  -- w 9 6E98
--before dac-- 1.1				spi_start_reg_v <= '1';
--before dac-- 1.1			elsif one_pls_dpram_cnt = X"BCD" then -- BCF 3023
--before dac-- 1.1				spi_w_data <= X"000A020D";  -- w A 020D  
--before dac-- 1.1				spi_start_reg_v <= '1';
--before dac-- 1.1				
--before dac-- 1.1			elsif one_pls_dpram_cnt = X"F9D" then -- F9F 3999 (4000)
--before dac-- 1.1				spi_w_data <= X"00097AE1";  -- w 9 7AE1
--before dac-- 1.1				spi_start_reg_v <= '1';
--before dac-- 1.1				
--before dac-- 1.1			elsif one_pls_dpram_cnt = X"385" then -- 1387 4999 (5000)
--before dac-- 1.1				spi_w_data <= X"00098A3D";  -- w 9 8A3D
--before dac-- 1.1				spi_start_reg_v <= '1';
--before dac-- 1.1				
--before dac-- 1.1			elsif one_pls_dpram_cnt = X"76D" then -- 176F 5999 (6000)
--before dac-- 1.1				spi_w_data <= X"00098F5C";  -- w 9 8F5C
--before dac-- 1.1				spi_start_reg_v <= '1';			
--before dac-- 1.1			else
--before dac-- 1.1				spi_start_reg_v <= '0';
--before dac-- 1.1			end if;
--before dac
--before dac-- 1.0 			if one_pls_dpram_cnt = X"7CD" then -- 7CF 1999 (2000)
--before dac-- 1.0 				spi_w_data <= X"00096E98";  -- w 9 6E98
--before dac-- 1.0 				spi_start_reg_v <= '1';
--before dac-- 1.0 			elsif one_pls_dpram_cnt = X"7E5" then -- 7E7 2023
--before dac-- 1.0 				spi_w_data <= X"000A051F";  -- w A 051F  
--before dac-- 1.0 				spi_start_reg_v <= '1';
--before dac-- 1.0 				
--before dac-- 1.0 			elsif one_pls_dpram_cnt = X"BB5" then -- BB7 2999 (3000)
--before dac-- 1.0 				spi_w_data <= X"00097AE1";  -- w 9 7AE1
--before dac-- 1.0 				spi_start_reg_v <= '1';
--before dac-- 1.0 			elsif one_pls_dpram_cnt = X"BCD" then -- BCF 3023
--before dac-- 1.0 				spi_w_data <= X"000A020D";  -- w A 020D  
--before dac-- 1.0 				spi_start_reg_v <= '1';
--before dac-- 1.0 				
--before dac-- 1.0 			elsif one_pls_dpram_cnt = X"F9D" then -- F9F 3999 (4000)
--before dac-- 1.0 				spi_w_data <= X"0009851F";  -- w 9 851F
--before dac-- 1.0 				spi_start_reg_v <= '1';
--before dac-- 1.0 				
--before dac-- 1.0 			elsif one_pls_dpram_cnt = X"385" then -- 1387 4999 (5000)
--before dac-- 1.0 				spi_w_data <= X"00098F5C";  -- w 9 8F5C
--before dac-- 1.0 				spi_start_reg_v <= '1';
--before dac-- 1.0 				
--before dac-- 1.0 -- 1.1			elsif one_pls_dpram_cnt = X"76D" then -- 176F 5999 (6000)
--before dac-- 1.0 -- 1.1				spi_w_data <= X"00098F5C";  -- w 9 8F5C
--before dac-- 1.0 -- 1.1				spi_start_reg_v <= '1';			
--before dac-- 1.0 			else
--before dac-- 1.0 				spi_start_reg_v <= '0';
--before dac-- 1.0 			end if;
--before dac
--before dac--   			if one_pls_dpram_cnt = X"7CD" then -- 7CF 1999 (2000)
--before dac--   				spi_w_data <= X"00096E98";  -- w 9 6E98
--before dac--   				spi_start_reg_v <= '1';
--before dac--   			elsif one_pls_dpram_cnt = X"7E5" then -- 7E7 2023
--before dac--   				spi_w_data <= X"000A051F";  -- w A 051F  
--before dac--   				spi_start_reg_v <= '1';
--before dac--   				
--before dac--   			elsif one_pls_dpram_cnt = X"BB5" then -- BB7 2999 (3000)
--before dac--   				spi_w_data <= X"00097AE1";  -- w 9 7AE1
--before dac--   				spi_start_reg_v <= '1';
--before dac--   			elsif one_pls_dpram_cnt = X"BCD" then -- BCF 3023
--before dac--   				spi_w_data <= X"000A020D";  -- w A 020D  
--before dac--   				spi_start_reg_v <= '1';
--before dac--   				
--before dac--   			elsif one_pls_dpram_cnt = X"F9D" then -- F9F 3999 (4000)
--before dac--   				spi_w_data <= X"0009851F";  -- w 9 851F
--before dac--   				spi_start_reg_v <= '1';
--before dac--   				
--before dac--   			elsif one_pls_dpram_cnt = X"385" then -- 1387 4999 (5000)
--before dac--   				spi_w_data <= X"00098F5C";  -- w 9 8F5C
--before dac--   				spi_start_reg_v <= '1';
--before dac--   				
--before dac--   -- 1.1			elsif one_pls_dpram_cnt = X"76D" then -- 176F 5999 (6000)
--before dac--   -- 1.1				spi_w_data <= X"00098F5C";  -- w 9 8F5C
--before dac--   -- 1.1				spi_start_reg_v <= '1';			
--before dac--   			else
--before dac--   				spi_start_reg_v <= '0';
--before dac--   			end if;
--before dac
--before dac-- Excelitas V1.1
--before dac			-- 1 write 37.5MHz 26.7nsec , spi 50MHz 20nsec min 30 clock 600nsec / 25 clock need
--before dac--			if one_pls_dpram_cnt = X"1DB" then --  (2000 500 -> 475 1DB)
--before dac			if dpram_wraddress_cnt(11 downto 0) = X"1DB" then
--before dac				spi_w_data <= X"00090A3E";  -- w 9 0A3E
--before dac				spi_start_reg_v <= '1';
--before dac				
--before dac--			elsif one_pls_dpram_cnt = X"2D1" then -- (3000 750 -> 725 2D5)
--before dac			elsif dpram_wraddress_cnt(11 downto 0) = X"2D1" then
--before dac				spi_w_data <= X"00092E15";  -- w 9 2E15
--before dac				spi_start_reg_v <= '1';
--before dac--			elsif one_pls_dpram_cnt = X"2EA" then -- (3000 750 -> 725 2D5 -> 750 2EE)
--before dac			elsif dpram_wraddress_cnt(11 downto 0) = X"2EA" then
--before dac				spi_w_data <= X"000A147B";  -- w A 147B  
--before dac				spi_start_reg_v <= '1';
--before dac				
--before dac--			elsif one_pls_dpram_cnt = X"3CB" then -- (4000 1000 -> 975 3CF)
--before dac			elsif dpram_wraddress_cnt(11 downto 0) = X"3CB" then
--before dac				spi_w_data <= X"000947AE";  -- w 9 47AE
--before dac				spi_start_reg_v <= '1';
--before dac--			elsif one_pls_dpram_cnt = X"3E4" then -- (4000 1000 -> 975 3CF -> 1000 3E8)
--before dac			elsif dpram_wraddress_cnt(11 downto 0) = X"3E4" then
--before dac				spi_w_data <= X"000A0F5D";  -- A 9 0F5D
--before dac				spi_start_reg_v <= '1';
--before dac				
--before dac--			elsif one_pls_dpram_cnt = X"4C5" then -- (5000 1250 -> 1225 4C9)
--before dac			elsif dpram_wraddress_cnt(11 downto 0) = X"4C5" then
--before dac				spi_w_data <= X"00095C29";  -- w 9 5C29
--before dac				spi_start_reg_v <= '1';
--before dac--			elsif one_pls_dpram_cnt = X"4CE" then -- (5000 1250 -> 1225 4C9 -> 1250 4E2)
--before dac			elsif dpram_wraddress_cnt(11 downto 0) = X"4CE" then
--before dac				spi_w_data <= X"000A0D50";  -- w A 0D50
--before dac				spi_start_reg_v <= '1';
--before dac				
--before dac--			elsif one_pls_dpram_cnt = X"5B9" then -- (6000 1500 -> 1475 5C3)
--before dac			elsif dpram_wraddress_cnt(11 downto 0) = X"5B9" then
--before dac				spi_w_data <= X"00096666";  -- w 9 6666
--before dac				spi_start_reg_v <= '1';			
--before dac--			elsif one_pls_dpram_cnt = X"5D9" then -- (6000 1500 -> 1475 5C3 -> 1500 5DC)
--before dac			elsif dpram_wraddress_cnt(11 downto 0) = X"5D9" then
--before dac				spi_w_data <= X"000A0A3E";  -- w A 0A3E
--before dac				spi_start_reg_v <= '1';
--before dac
--before dac			else
--before dac				spi_start_reg_v <= '0';
--before dac			end if;
--before dac
--before dac			if dpram_wraddress_cnt(11 downto 0) = X"001" then
--before dac				spi_using_cnt_v <= '1';
--before dac			elsif dpram_wraddress_cnt(11 downto 0) = X"E9C" then
--before dac				spi_using_cnt_v <= '0';
--before dac			end if;
--before dac			
--before dac		end if;
--before dac	end process;
--before dac		
--before dac  BND_TEST_GO.spi_start_reg_v <= spi_start_reg_v;
--before dac  BND_TEST_GO.spi_if_reg_v <= spi_w_data;
--before dac  BND_TEST_GO.spi_using_cnt_v <= spi_using_cnt_v;
  
-------------------------------------------------------------------------------
--pll_37_5m_p0_clk
--pll_37_5m_p90_clk
--pll_37_5m_p180_clk
--pll_37_5m_p270_clk
--pll_37_5m_sel_clk

-- new dac ad9106

  BND_TEST_GO.rxm_dac_trg <= rxm_dac_trg;
	process(RSTn_I, pll_37_5m_p0_clk) 
	begin
		if RSTn_I = '0' then
			rxm_dac_trg <= '1';
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if dpram_wraddress_cnt = X"000" and NIOSREG_GI.rxm_rampping_mask = '0' then 
				rxm_dac_trg <= '0';
			else 
				rxm_dac_trg <= '1';
			end if;
			
		end if;
	end process;
	
	
	process(pll_37_5m_sel) 
	begin
		if pll_37_5m_sel = "00" then
			pll_37_5m_sel_clk <= pll_37_5m_p0_clk;
		elsif pll_37_5m_sel = "01" then
			pll_37_5m_sel_clk <= pll_37_5m_p90_clk;
		elsif pll_37_5m_sel = "10" then
			pll_37_5m_sel_clk <= pll_37_5m_p180_clk;
		else
			pll_37_5m_sel_clk <= pll_37_5m_p270_clk;
		end if;
	end process;
	-- Experimental sample-age alignment: nonzero phases use one extra P0 stage.
	-- Phase0 selection is retained. Verify fitted edge timing and hardware counts.
	process(pll_37_5m_sel, pll_37_5m_sel_clk) 
	begin
		if pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
			if pll_37_5m_sel = "00" then
				loopback_sig_in <= loopback_sig_375_0_d2 & loopback_sig_375_90_d2 & loopback_sig_375_180_d2 & loopback_sig_375_270_d2 ;
			--                           MSB later                                                LSB  aliear	
			elsif pll_37_5m_sel = "01" then
				loopback_sig_in <= loopback_sig_375_90_d3 & loopback_sig_375_180_d3 & loopback_sig_375_270_d3 & loopback_sig_375_0_d2  ;
			elsif pll_37_5m_sel = "10" then
				loopback_sig_in <= loopback_sig_375_180_d3 & loopback_sig_375_270_d3 & loopback_sig_375_0_d2 & loopback_sig_375_90_d2 ; 
			else
				loopback_sig_in <= loopback_sig_375_270_d3 & loopback_sig_375_0_d2 & loopback_sig_375_90_d2 & loopback_sig_375_180_d2 ; 
			end if;
		end if;
	end process;
	process(pll_37_5m_sel_clk) 
	begin
		if pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
			loopback_sig_in_m <= loopback_sig_in; 
			loopback_sig_in_n <= loopback_sig_in_m; 
--			loopback_sig_in_sel <= loopback_sig_in_n(0) &  loopback_sig_in_m(3 downto 0) & loopback_sig_in(3) ; -- move
		end if;
	end process;
	loopback_sig_in_sel <= loopback_sig_in_n(0) &  loopback_sig_in_m(3 downto 0) & loopback_sig_in(3) ;
	                       -- <-- later
--	loopback_sig_in_sel(5) <= loopback_sig_in_n(0);
--	loopback_sig_in_sel(4) <= loopback_sig_in_m(3) ;
--	loopback_sig_in_sel(3) <= loopback_sig_in_m(2) ;
--	loopback_sig_in_sel(2) <= loopback_sig_in_m(1) ;
--	loopback_sig_in_sel(1) <= loopback_sig_in_m(0) ;
--	loopback_sig_in_sel(0) <= loopback_sig_in(3) ;
						   
-- 0502 imsi test loopback_sig_in_d <= loopback_sig_0_d & loopback_sig_90_d & loopback_sig_180_d & loopback_sig_270_d;
--for test	process(pll_37_5m_sel_clk) 
--for test	begin
--for test		if pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
--for test			loopback_sig_in_d <= loopback_sig_in_sel(4 downto 1);
--for test		end if;
--for test	end process;

-- '1' detect asign
    process(pll_37_5m_sel_clk) 
    begin
    	if pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
--2609 add shift 2    	    loopback_sig_in_d(3 downto 0) <= loopback_sig_in_m(3 downto 0);
    	    loopback_sig_in_m2(3 downto 0) <= loopback_sig_in_m(3 downto 0);
    	    loopback_sig_in_m3(3 downto 0) <= loopback_sig_in_m2(3 downto 0);
    	    loopback_sig_in_d(3 downto 0) <= loopback_sig_in_m3(3 downto 0);
    	end if;
    end process;	
	
--	process(pll_37_5m_sel_clk) 
--	begin
--		if pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
--			if    loopback_sig_in_sel = "000010" then
--				 loopback_sig_in_d <= "0001" ; 
--			elsif loopback_sig_in_sel = "000011" then
--				    loopback_sig_in_d <= "0001" ; 
--			elsif loopback_sig_in_sel = "000100" then
--				    loopback_sig_in_d <= "0010" ; 
--			elsif loopback_sig_in_sel = "000101" then
--				    loopback_sig_in_d <= "0010" ; 
--			elsif loopback_sig_in_sel = "000110" then
--				    loopback_sig_in_d <= "0010" ; 
--			elsif loopback_sig_in_sel = "000111" then -- *
--				    loopback_sig_in_d <= "0010" ; 
--			elsif loopback_sig_in_sel = "001000" then
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "001001" then
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "001010" then
--			 	    loopback_sig_in_d <= "0101" ; 
--			elsif loopback_sig_in_sel = "001011" then
--				    loopback_sig_in_d <= "0101" ; 
--			elsif loopback_sig_in_sel = "001100" then
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "001101" then
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "001110" then -- *
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "001111" then
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "010000" then
--				    loopback_sig_in_d <= "1000" ; 
--			elsif loopback_sig_in_sel = "010001" then
--				    loopback_sig_in_d <= "1000" ; 
--			elsif loopback_sig_in_sel = "010010" then
--				    loopback_sig_in_d <= "1001" ; 
--			elsif loopback_sig_in_sel = "010011" then
--				    loopback_sig_in_d <= "1001" ; 
--			elsif loopback_sig_in_sel = "010100" then
--				    loopback_sig_in_d <= "1010" ; 
--			elsif loopback_sig_in_sel = "010101" then
--				    loopback_sig_in_d <= "1010" ; 
--			elsif loopback_sig_in_sel = "010110" then
--				    loopback_sig_in_d <= "1010" ; 
--			elsif loopback_sig_in_sel = "010111" then -- *
--				    loopback_sig_in_d <= "1010" ; 
--			elsif loopback_sig_in_sel = "011000" then
--				    loopback_sig_in_d <= "1000" ; 
--			elsif loopback_sig_in_sel = "011001" then
--			        loopback_sig_in_d <= "1000" ; 
--			elsif loopback_sig_in_sel = "011010" then
--				    loopback_sig_in_d <= "1001" ; 
--			elsif loopback_sig_in_sel = "011011" then
--			        loopback_sig_in_d <= "1001" ; 
--			elsif loopback_sig_in_sel = "011100" then -- *
--				    loopback_sig_in_d <= "1000" ; 
--			elsif loopback_sig_in_sel = "011101" then -- *
--				    loopback_sig_in_d <= "1000" ; 
--			elsif loopback_sig_in_sel = "011110" then
--				    loopback_sig_in_d <= "1000" ; 
--			elsif loopback_sig_in_sel = "011111" then -- add
--				    loopback_sig_in_d <= "1000" ;  
----			elsif loopback_sig_in_sel = "100001" then -- add
----				    loopback_sig_in_d <= "0000" ; 
--			elsif loopback_sig_in_sel = "100010" then -- add
--				    loopback_sig_in_d <= "0001" ; 
--			elsif loopback_sig_in_sel = "100011" then -- add
--				    loopback_sig_in_d <= "0001" ; 
--			elsif loopback_sig_in_sel = "100111" then -- add
--				    loopback_sig_in_d <= "0010" ; 
--			elsif loopback_sig_in_sel = "101000" then -- add
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "101001" then -- add
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "101010" then -- add
--				    loopback_sig_in_d <= "0101" ; 
--			elsif loopback_sig_in_sel = "101011" then -- add
--				    loopback_sig_in_d <= "0101" ; 
--			elsif loopback_sig_in_sel = "101100" then -- add
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "101101" then -- add
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "101110" then -- add
--				    loopback_sig_in_d <= "0100" ; 
--			elsif loopback_sig_in_sel = "101111" then -- add
--				    loopback_sig_in_d <= "0100" ;  
----			elsif loopback_sig_in_sel = "110000" then
----				    loopback_sig_in_d <= "0000" ; 
----			elsif loopback_sig_in_sel = "110001" then
----				    loopback_sig_in_d <= "0000" ; 
--			elsif loopback_sig_in_sel = "110010" then
--				    loopback_sig_in_d <= "0001" ; 
--			elsif loopback_sig_in_sel = "110011" then
--				    loopback_sig_in_d <= "0001" ; 
--			elsif loopback_sig_in_sel = "110100" then
--				    loopback_sig_in_d <= "0010" ; 
--			elsif loopback_sig_in_sel = "110101" then
--				    loopback_sig_in_d <= "0010" ; 
--			elsif loopback_sig_in_sel = "110110" then
--				    loopback_sig_in_d <= "0010" ; 
--			elsif loopback_sig_in_sel = "110111" then
--				    loopback_sig_in_d <= "0010" ; 
----			elsif loopback_sig_in_sel = "111000" then
----				    loopback_sig_in_d <= "0000" ; 
----			elsif loopback_sig_in_sel = "110000" then
----				    loopback_sig_in_d <= "0000" ; 
----			elsif loopback_sig_in_sel = "111000" then -- *
----				    loopback_sig_in_d <= "0000" ; 
----			elsif loopback_sig_in_sel = "111110" then -- add
----				    loopback_sig_in_d <= "0000" ; 
----			elsif loopback_sig_in_sel = "11111" then
----				loopback_sig_in_d <= "1010" ; 
--			else
--				loopback_sig_in_d <= "0000" ; 
--			end if;
--		end if;
--	end process;	
	
	
	
	
--	process(pll_37_5m_sel_clk) 
--	begin
--		if pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
--			if loopback_sig_in_sel(4 downto 1) = "1110" then -- add
--				    loopback_sig_in_d <= "1010" ; 
--			elsif loopback_sig_in_sel(4 downto 1) = "0111" then
--				loopback_sig_in_d <= "0101" ; 
--			elsif loopback_sig_in_sel(4 downto 1) = "1111" then
--				loopback_sig_in_d <= "1010" ; 
--			else
--				loopback_sig_in_d <= "1000" ; 
--			end if;
--
--		end if;
--	end process;	
	
--	process(RSTn_I, pls_test_st, pll_37_5m_sel_clk) 
--	begin
--		if RSTn_I = '0' then	
--			one_pls_15000d4_cnt <= X"EAF" ;
--		elsif pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
--			if pls_test_st = '1' then 
--				one_pls_15000d4_cnt <= (others => '0') ;
--			else 
--				if one_pls_15000d4_cnt /= X"EAF" then -- h0~hffff : 0~4095 -- h0~hEAF : 0~3759 (0~15036) 
--					one_pls_15000d4_cnt <= one_pls_15000d4_cnt + '1';
--				end if;
--			end if;
--		end if;
--	end process;	
	process(RSTn_I, pls_test_st, pll_37_5m_sel_clk) 
	begin
		if RSTn_I = '0' then	
			one_pls_dpram_m_cnt <= X"EA6" ;
		elsif pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
			if pls_test_st = '1' then 
				one_pls_dpram_m_cnt <= (others => '0') ;
			else 
				if one_pls_dpram_m_cnt /= X"EA6" then -- 0~3749(0~14999)  -- h0~hEA5 
					one_pls_dpram_m_cnt <= one_pls_dpram_m_cnt + '1';
				end if;
			end if;
		end if;
	end process;
	process(RSTn_I, pll_37_5m_sel_clk, one_pls_dpram_m_cnt) 
	begin
		if RSTn_I = '0' then	
			one_pls_dpram_w_time <= '0' ;
		elsif pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
			if one_pls_dpram_m_cnt = X"000" then  
				one_pls_dpram_w_time <= '1';
			elsif one_pls_dpram_m_cnt = X"EA5" then   
				one_pls_dpram_w_time <= '0' ;
			end if;
		end if;
	end process;	
	
	process(RSTn_I,  pll_37_5m_sel_clk) 
	begin
		if RSTn_I = '0' then	
			one_pls_dpram_cnt <= X"EA6" ;
		elsif pll_37_5m_sel_clk'event and pll_37_5m_sel_clk = '1' then
			one_pls_dpram_cnt <= one_pls_dpram_m_cnt;
		end if;
	end process;	
	
	
--------------------------------------------------------------------------------------------------------	
	
	dpram_a12d64_accum_3210   : dpram_a12d64_2p
	port map(
		aclr_a		=> not RSTn_I   ,
		aclr_b		=> not RSTn_I   ,
		clock_a		=> pll_75m_clk   ,
		clock_b		=> pll_75m_clk   ,
		wren_a		=> ac_dpram_a12d64_wren   ,
		address_a	=> ac_dpram_wraddress, 
		data_a		=> ac_dpram_wr_data_64   ,
		rden_a		=> transfer_read, 
		q_a			=> ac_dpram_qb_rd_data_64    ,
		address_b	=> ac_dpram_b_address_buf, 
		wren_b		=> transfer_clear, 
		data_b		=> (others => '0') , 
		rden_b		=> '1', 
		q_b			=> ac_dpram_rd_data_64   
	); 
	process(pll_75m_clk, pll_37_5m_sel_clk, loopback_sig_in_d(3 downto 0))
	begin
		if pll_75m_clk'event and pll_75m_clk = '1' then	
			if pll_37_5m_sel_clk = '1' and one_pls_dpram_w_time = '1' then
			ac_dpram_a12d64_wren <= loopback_sig_in_d(3) or loopback_sig_in_d(2) or loopback_sig_in_d(1) or loopback_sig_in_d(0); 
			else
			ac_dpram_a12d64_wren <= '0';
			end if;
		end if;
	end process;	
	
	ac_dpram_wr_data_64(63 downto 48) <= ac_dpram_rd_data_64(63 downto 48) + loopback_sig_in_d(3);	
	ac_dpram_wr_data_64(47 downto 32) <= ac_dpram_rd_data_64(47 downto 32) + loopback_sig_in_d(2);	
	ac_dpram_wr_data_64(31 downto 16) <= ac_dpram_rd_data_64(31 downto 16) + loopback_sig_in_d(1);	
	ac_dpram_wr_data_64(15 downto 0 ) <= ac_dpram_rd_data_64(15 downto 0 ) + loopback_sig_in_d(0);	

    ac_dpram_wraddress <= transfer_read_addr when intv_5ms_dpram_trs='1' else one_pls_dpram_cnt - '1';
    ac_dpram_b_address_buf <= transfer_clear_addr when intv_5ms_dpram_trs='1' else one_pls_dpram_cnt;

-----------------------------------------------------------------------------------------------------------------------------------------	
	
  BND_TEST_GO.ac_dpram_rd_data_v <= ac_dpram_nios_rd_data_64(31 downto 0) when NIOSREG_GI.ac_dpram_rd_add_v(0) = '1' else
									ac_dpram_nios_rd_data_64(63 downto 32) ; 
	
	process(RSTn_I, pll_37_5m_p0_clk)
	begin
		if RSTn_I = '0' then
			intv_5ms_trs <= '0';
		elsif pll_37_5m_p0_clk'event and pll_37_5m_p0_clk = '1' then
			if intv_5ms_cnt = X"00FFF" then 
				intv_5ms_trs <= '1'; 
			elsif intv_5ms_cnt = X"01EA5" then   -- 0~3749 0~1874 : 
				intv_5ms_trs <= '0';
			end if;			
		end if;
	end process;	
--nios
	dpram_a12d64_accum_nios   : dpram_a12d64_2p
	port map(
		aclr_a		=> not RSTn_I   ,
		aclr_b		=> not RSTn_I   ,
		clock_a		=> pll_75m_clk   ,
		clock_b		=> pll_75m_clk   ,
		wren_a		=> ac_dpram_nios_wren   ,
		address_a	=> ac_dpram_nios_wraddress, 
		data_a		=> ac_dpram_nios_wr_data_64   ,
		rden_a		=> NIOSREG_GI.ac_dpram_rd_en,
		q_a			=> ac_dpram_nios_rd_data_64    ,
		address_b	=> ac_dpram_b_nios_address_buf, 
		wren_b		=> clr_2p_det      ,
		data_b		=> (others => '0') , 
		rden_b		=> '1', 
		q_b			=> ac_dpram_b_nios_rd_data_64   
	); 
    ac_dpram_nios_wraddress <= NIOSREG_GI.ac_dpram_rd_add_v(12 downto 1) when NIOSREG_GI.ac_dpram_rd_en='1' else transfer_commit_addr;
    ac_dpram_b_nios_address_buf <= transfer_read_addr when intv_5ms_dpram_trs='1' else
      dpram_wraddress_2p_clr_cnt(11 downto 0) when clr_2p_det='1' else X"000";

--no thrsh	ac_dpram_data_sh_d(63 downto 48) <= ac_dpram_qb_rd_data_64(63 downto 48) ;
--no thrsh	ac_dpram_data_sh_d(47 downto 32) <= ac_dpram_qb_rd_data_64(47 downto 32) ;
--no thrsh	ac_dpram_data_sh_d(31 downto 16) <= ac_dpram_qb_rd_data_64(31 downto 16) ;
--no thrsh	ac_dpram_data_sh_d(15 downto 0 ) <= ac_dpram_qb_rd_data_64(15 downto 0 ) ;
	process(NIOSREG_GI.slot_rx_trsd_reg_v)
	begin
			if NIOSREG_GI.slot_rx_trsd_reg_v(4 downto 1) = "0000" then
				ac_dpram_data_sh_d(63 downto 48) <= ac_dpram_qb_rd_data_64(63 downto 48) ;
				ac_dpram_data_sh_d(47 downto 32) <= ac_dpram_qb_rd_data_64(47 downto 32) ;
				ac_dpram_data_sh_d(31 downto 16) <= ac_dpram_qb_rd_data_64(31 downto 16) ;
				ac_dpram_data_sh_d(15 downto 0 ) <= ac_dpram_qb_rd_data_64(15 downto 0 ) ;
			elsif NIOSREG_GI.slot_rx_trsd_reg_v(4 downto 1) = "0010" then
				if ac_dpram_qb_rd_data_64(63 downto 50) = "00000000000000" then
					ac_dpram_data_sh_d(63 downto 48) <= ac_dpram_qb_rd_data_64(63 downto 50) & "00";
				else
					ac_dpram_data_sh_d(63 downto 48) <= ac_dpram_qb_rd_data_64(63 downto 48) ;
				end if;
				if ac_dpram_qb_rd_data_64(47 downto 34) = "00000000000000" then
					ac_dpram_data_sh_d(47 downto 32) <= ac_dpram_qb_rd_data_64(47 downto 34) & "00";
				else
					ac_dpram_data_sh_d(47 downto 32) <= ac_dpram_qb_rd_data_64(47 downto 32) ;
				end if;
				if ac_dpram_qb_rd_data_64(31 downto 18) = "00000000000000" then
					ac_dpram_data_sh_d(31 downto 16) <= ac_dpram_qb_rd_data_64(31 downto 18) & "00";
				else
					ac_dpram_data_sh_d(31 downto 16) <= ac_dpram_qb_rd_data_64(31 downto 16) ;
				end if;
				if ac_dpram_qb_rd_data_64(15 downto 2 ) = "00000000000000" then
					ac_dpram_data_sh_d(15 downto 0 ) <= ac_dpram_qb_rd_data_64(15 downto 2 ) & "00";
				else
					ac_dpram_data_sh_d(15 downto 0 ) <= ac_dpram_qb_rd_data_64(15 downto 0 ) ;
				end if;
			elsif NIOSREG_GI.slot_rx_trsd_reg_v(4 downto 1) = "0100" then
				if ac_dpram_qb_rd_data_64(63 downto 51) = "0000000000000" then
					ac_dpram_data_sh_d(63 downto 48) <= ac_dpram_qb_rd_data_64(63 downto 51) & "000";
				else
					ac_dpram_data_sh_d(63 downto 48) <= ac_dpram_qb_rd_data_64(63 downto 48) ;
				end if;
				if ac_dpram_qb_rd_data_64(47 downto 35) = "0000000000000" then
					ac_dpram_data_sh_d(47 downto 32) <= ac_dpram_qb_rd_data_64(47 downto 35) & "000";
				else
					ac_dpram_data_sh_d(47 downto 32) <= ac_dpram_qb_rd_data_64(47 downto 32) ;
				end if;
				if ac_dpram_qb_rd_data_64(31 downto 19) = "0000000000000" then
					ac_dpram_data_sh_d(31 downto 16) <= ac_dpram_qb_rd_data_64(31 downto 19) & "000";
				else
					ac_dpram_data_sh_d(31 downto 16) <= ac_dpram_qb_rd_data_64(31 downto 16) ;
				end if;
				if ac_dpram_qb_rd_data_64(15 downto 3) = "0000000000000" then
					ac_dpram_data_sh_d(15 downto 0 ) <= ac_dpram_qb_rd_data_64(15 downto 3 ) & "000";
				else
					ac_dpram_data_sh_d(15 downto 0 ) <= ac_dpram_qb_rd_data_64(15 downto 0 ) ;
				end if;
			elsif NIOSREG_GI.slot_rx_trsd_reg_v(4 downto 1) = "1000" then
				if ac_dpram_qb_rd_data_64(63 downto 52) = "000000000000" then
					ac_dpram_data_sh_d(63 downto 48) <= ac_dpram_qb_rd_data_64(63 downto 52) & "0000";
				else
					ac_dpram_data_sh_d(63 downto 48) <= ac_dpram_qb_rd_data_64(63 downto 48) ;
				end if;
				if ac_dpram_qb_rd_data_64(47 downto 36) = "000000000000" then
					ac_dpram_data_sh_d(47 downto 32) <= ac_dpram_qb_rd_data_64(47 downto 36) & "0000";
				else
					ac_dpram_data_sh_d(47 downto 32) <= ac_dpram_qb_rd_data_64(47 downto 32) ;
				end if;
				if ac_dpram_qb_rd_data_64(31 downto 20) = "000000000000" then
					ac_dpram_data_sh_d(31 downto 16) <= ac_dpram_qb_rd_data_64(31 downto 20) & "0000";
				else
					ac_dpram_data_sh_d(31 downto 16) <= ac_dpram_qb_rd_data_64(31 downto 16) ;
				end if;
				if ac_dpram_qb_rd_data_64(15 downto 4) = "000000000000" then
					ac_dpram_data_sh_d(15 downto 0 ) <= ac_dpram_qb_rd_data_64(15 downto 4 ) & "0000";
				else
					ac_dpram_data_sh_d(15 downto 0 ) <= ac_dpram_qb_rd_data_64(15 downto 0 ) ;
				end if;
			end if;
	end process;
---------------------------------------------------------------------------------

	BND_TEST_GO.rsv_sht_trg_in_det <= rsv_sht_trg_in_det;
	process(RSTn_I, pll_150m_clk, NIOSREG_GI.det_clr_reg_v) -- NIOSREG_GI.txm_cfg_reg_v(0)) -- NIOSREG_GI.txm_rst_reg_v)
	begin
		if RSTn_I = '0' or NIOSREG_GI.det_clr_reg_v = '1'then
			rsv_sht_trg_in_d	<= (others => '0') ;
			rsv_sht_trg_in_det <= '0';	
		elsif pll_150m_clk'event and pll_150m_clk = '1' then 
			rsv_sht_trg_in_d(0) <= RSV_SHT_TRG_I; -- one_pls_dpram_w_time; --intv_5ms_trs; --pls_150_end; -- imsi rsv_sht_trg_in; -- 0226
			rsv_sht_trg_in_d(3 downto 1) <= rsv_sht_trg_in_d(2 downto 0);
			if rsv_sht_trg_in_d(3) = '0'  and rsv_sht_trg_in_d(2) = '1' then 
				rsv_sht_trg_in_det <= '1';			
			end if;			
		end if;
	end process;



	BND_TEST_GO.snd_stop_ne_adc_mp572_det <= snd_stop_ne_adc_mp572_det;
	process(RSTn_I, pll_150m_clk, NIOSREG_GI.det_clr_reg_v) -- NIOSREG_GI.txm_cfg_reg_v(0)) -- NIOSREG_GI.txm_rst_reg_v)
	begin
		if RSTn_I = '0' or NIOSREG_GI.det_clr_reg_v = '1'then
			snd_stop_ne_adc_mp572_d	<= (others => '0') ;
			snd_stop_ne_adc_mp572_det <= '0';	
		elsif pll_150m_clk'event and pll_150m_clk = '1' then
			snd_stop_ne_adc_mp572_d(0) <= SND_STOP_NE_ADC_MP572_O; -- ac_dpram_a12d64_wren; -- pls_test_st; -- ac_dpram_a12d64_wren; -- imsi rsv_sht_trg_in; -- 0226
			snd_stop_ne_adc_mp572_d(3 downto 1) <= snd_stop_ne_adc_mp572_d(2 downto 0);
			if snd_stop_ne_adc_mp572_d(3) = '0' and snd_stop_ne_adc_mp572_d(2) = '1' then 
				snd_stop_ne_adc_mp572_det <= '1';			
			end if;			
		end if;
	end process;

-------------------------------------------------------------------

	process(RSTn_I, pll_75m_clk)
	begin
		if RSTn_I = '0' then
            ramping_st_0 <= '0';			
            ramping_st_1 <= '0';			
--928            ramping_st <= '0';			
		elsif pll_75m_clk'event and pll_75m_clk = '1' then
--260923            ramping_st_0 <= pls_test_st_d1;	
            ramping_st_0 <= RSV_SHT_TRG_I;		 				
            ramping_st_1 <= ramping_st_0;						
--928            ramping_st <= ramping_st_0 and not(ramping_st_1) ;						
		end if;
	end process;
    ramping_st <= ramping_st_0 and not(ramping_st_1) ;						
	
	process(RSTn_I, ramping_st, pll_75m_clk) 
	begin
		if RSTn_I = '0' then	
			ramping_cnt <= X"1D4C" ; -- 7500 X"EA6" 3750;
		elsif pll_75m_clk'event and pll_75m_clk = '1' then
			if ramping_st = '1' then 
				ramping_cnt <= (others => '0') ;
			else 
				if ramping_cnt /= X"1D4C" then -- X"EA6" then -- 0~3749(0~14999)  -- h0~hEA5 
					ramping_cnt <= ramping_cnt + '1';
				end if;
			end if;
		end if;
	end process;

-------------------------------------------------------------------------------------

	process(RSTn_I, ramping_st, pll_75m_clk) 
	begin
		if RSTn_I = '0' or ramping_st = '1' then   -- X"0000"
-- Excelitas ramping start		
--			ramping_data_i <= X"1C63"; -- I data
--			ramping_data_q <= X"1CEB"; -- Q data

-- Phlux ramping start
			ramping_data_i <= X"1CA7"; -- I data
			ramping_data_q <= X"1CEB"; -- Q data		
--260923		elsif pll_75m_clk'event and pll_75m_clk = '1' then	
		elsif pll_75m_clk'event and pll_75m_clk = '1' then	


-- Excelitas ramping			
--No.1  (Time us:0.000) cnt:0(0x000)  I:0x1C63  Q:0x1CEB  (compensated start, was old 240ns point)
--				if ramping_cnt(15 downto 0) = "0000000000000000" then -- X"000"
--					ramping_data_i <= X"1C63"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.2  (Time us:0.027) cnt:2(0x002)  I:0x1ACA  Q:0x1CEB
--				elsif ramping_cnt(15 downto 0) = "0000000000000010" then -- X"002"
--					ramping_data_i <= X"1ACA"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.3  (Time us:0.093) cnt:7(0x007)  I:0x1755  Q:0x1CEB
--				elsif ramping_cnt(15 downto 0) = "0000000000000111" then -- X"007"
--					ramping_data_i <= X"1755"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.4  (Time us:0.160) cnt:12(0x00C)  I:0x14F0  Q:0x1CEB
--				elsif ramping_cnt(15 downto 0) = "0000000000001100" then -- X"00C"
--					ramping_data_i <= X"14F0"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.5  (Time us:0.227) cnt:17(0x011)  I:0x128C  Q:0x1CEB
--				elsif ramping_cnt(15 downto 0) = "0000000000010001" then -- X"011"
--					ramping_data_i <= X"128C"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.6  (Time us:0.293) cnt:22(0x016)  I:0x10AF  Q:0x1CEB
--				elsif ramping_cnt(15 downto 0) = "0000000000010110" then -- X"016"
--					ramping_data_i <= X"10AF"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.7  (Time us:0.360) cnt:27(0x01B)  I:0x0F17  Q:0x1CEB
--				elsif ramping_cnt(15 downto 0) = "0000000000011011" then -- X"01B"
--					ramping_data_i <= X"0F17"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.8  (Time us:0.427) cnt:32(0x020)  I:0x0D7E  Q:0x1CEB
--				elsif ramping_cnt(15 downto 0) = "0000000000100000" then -- X"020"
--					ramping_data_i <= X"0D7E"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.9  (Time us:0.493) cnt:37(0x025)  I:0x0C53  Q:0x1CEB  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000000100101" then -- X"025"
--					ramping_data_i <= X"0C53"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.10 (Time us:0.560) cnt:42(0x02A)  I:0x0B27  Q:0x1CEB  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000000101010" then -- X"02A"
--					ramping_data_i <= X"0B27"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.11 (Time us:0.627) cnt:47(0x02F)  I:0x09FC  Q:0x1CEB  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000000101111" then -- X"02F"
--					ramping_data_i <= X"09FC"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.12 (Time us:0.693) cnt:52(0x034)  I:0x08D0  Q:0x1CEB  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000000110100" then -- X"034"
--					ramping_data_i <= X"08D0"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.13 (Time us:0.760) cnt:57(0x039)  I:0x07A5  Q:0x1CEB
--				elsif ramping_cnt(15 downto 0) = "0000000000111001" then -- X"039"
--					ramping_data_i <= X"07A5"; -- I data
--					ramping_data_q <= X"1CEB"; -- Q data
--No.14 (Time us:0.840) cnt:63(0x03F)  I:0x0733  Q:0x1D1C  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000000111111" then -- X"03F"
--					ramping_data_i <= X"0733"; -- I data
--					ramping_data_q <= X"1D1C"; -- Q data
--No.15 (Time us:0.933) cnt:70(0x046)  I:0x06AD  Q:0x1D55  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000001000110" then -- X"046"
--					ramping_data_i <= X"06AD"; -- I data
--					ramping_data_q <= X"1D55"; -- Q data
--No.16 (Time us:1.013) cnt:76(0x04C)  I:0x063A  Q:0x1D86  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000001001100" then -- X"04C"
--					ramping_data_i <= X"063A"; -- I data
--					ramping_data_q <= X"1D86"; -- Q data
--No.17 (Time us:1.093) cnt:82(0x052)  I:0x05C8  Q:0x1DB7
--				elsif ramping_cnt(15 downto 0) = "0000000001010010" then -- X"052"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1DB7"; -- Q data
--No.18 (Time us:1.173) cnt:88(0x058)  I:0x05C8  Q:0x1DF8  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000001011000" then -- X"058"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1DF8"; -- Q data
--No.19 (Time us:1.267) cnt:95(0x05F)  I:0x05C8  Q:0x1E44  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000001011111" then -- X"05F"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1E44"; -- Q data
--No.20 (Time us:1.347) cnt:101(0x065)  I:0x05C8  Q:0x1E86  (new, interpolated)
--				elsif ramping_cnt(15 downto 0) = "0000000001100101" then -- X"065"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1E86"; -- Q data
--No.21 (Time us:1.427) cnt:107(0x06B)  I:0x05C8  Q:0x1EC7
--				elsif ramping_cnt(15 downto 0) = "0000000001101011" then -- X"06B"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1EC7"; -- Q data
--No.22 (Time us:1.760) cnt:132(0x084)  I:0x05C8  Q:0x1EE9
--				elsif ramping_cnt(15 downto 0) = "0000000010000100" then -- X"084"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1EE9"; -- Q data
--No.23 (Time us:2.093) cnt:157(0x09D)  I:0x05C8  Q:0x1F0B
--				elsif ramping_cnt(15 downto 0) = "0000000010011101" then -- X"09D"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1F0B"; -- Q data
--No.24 (Time us:2.427) cnt:182(0x0B6)  I:0x05C8  Q:0x1F0B
--				elsif ramping_cnt(15 downto 0) = "0000000010110110" then -- X"0B6"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1F0B"; -- Q data
--No.25 (Time us:3.093) cnt:232(0x0E8)  I:0x05C8  Q:0x1F0B
--				elsif ramping_cnt(15 downto 0) = "0000000011101000" then -- X"0E8"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1F0B"; -- Q data
--No.26 (Time us:3.760) cnt:282(0x11A)  I:0x05C8  Q:0x1F0B
--				elsif ramping_cnt(15 downto 0) = "0000000100011010" then -- X"11A"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1F0B"; -- Q data
--No.27 (Time us:4.427) cnt:332(0x14C)  I:0x05C8  Q:0x1F0B
--				elsif ramping_cnt(15 downto 0) = "0000000101001100" then -- X"14C"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1F0B"; -- Q data
--No.28 (Time us:5.093) cnt:382(0x17E)  I:0x05C8  Q:0x1F0B
--				elsif ramping_cnt(15 downto 0) = "0000000101111110" then -- X"17E"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1F0B"; -- Q data
--No.29 (Time us:5.760) cnt:432(0x1B0)  I:0x05C8  Q:0x1F0B
--				elsif ramping_cnt(15 downto 0) = "0000000110110000" then -- X"1B0"
--					ramping_data_i <= X"05C8"; -- I data
--					ramping_data_q <= X"1F0B"; -- Q data
--				end if;	

-- Phlux ramping
--No.1  (Time us:0.000) cnt:0(0x000)  I:0x1CA7  Q:0x1CEB  (compensated start, old 10/15 absorbed)
				if ramping_cnt(15 downto 0) = "0000000000000000" then -- X"000"
					ramping_data_i <= X"1CA7"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.2  (Time us:0.027) cnt:2(0x002)  I:0x1CA7  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000000000010" then -- X"002"
					ramping_data_i <= X"1CA7"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.3  (Time us:0.093) cnt:7(0x007)  I:0x1CA7  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000000000111" then -- X"007"
					ramping_data_i <= X"1CA7"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.4  (Time us:0.160) cnt:12(0x00C)  I:0x1CA7  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000000001100" then -- X"00C"
					ramping_data_i <= X"1CA7"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.5  (Time us:0.227) cnt:17(0x011)  I:0x1CA7  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000000010001" then -- X"011"
					ramping_data_i <= X"1CA7"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.6  (Time us:0.293) cnt:22(0x016)  I:0x1BDA  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000000010110" then -- X"016"
					ramping_data_i <= X"1BDA"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.7  (Time us:0.360) cnt:27(0x01B)  I:0x1A42  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000000011011" then -- X"01B"
					ramping_data_i <= X"1A42"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.8  (Time us:0.427) cnt:32(0x020)  I:0x18AA  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000000100000" then -- X"020"
					ramping_data_i <= X"18AA"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.9  (Time us:0.493) cnt:37(0x025)  I:0x177E  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000000100101" then -- X"025"
					ramping_data_i <= X"177E"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.10 (Time us:0.560) cnt:42(0x02A)  I:0x1653  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000000101010" then -- X"02A"
					ramping_data_i <= X"1653"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.11 (Time us:0.627) cnt:47(0x02F)  I:0x1527  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000000101111" then -- X"02F"
					ramping_data_i <= X"1527"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.12 (Time us:0.693) cnt:52(0x034)  I:0x13FC  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000000110100" then -- X"034"
					ramping_data_i <= X"13FC"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.13 (Time us:0.760) cnt:57(0x039)  I:0x12D0  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000000111001" then -- X"039"
					ramping_data_i <= X"12D0"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.14 (Time us:0.827) cnt:62(0x03E)  I:0x11F6  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000000111110" then -- X"03E"
					ramping_data_i <= X"11F6"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.15 (Time us:0.893) cnt:67(0x043)  I:0x111C  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001000011" then -- X"043"
					ramping_data_i <= X"111C"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.16 (Time us:0.960) cnt:72(0x048)  I:0x1043  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001001000" then -- X"048"
					ramping_data_i <= X"1043"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.17 (Time us:1.027) cnt:77(0x04D)  I:0x0F69  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001001101" then -- X"04D"
					ramping_data_i <= X"0F69"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.18 (Time us:1.093) cnt:82(0x052)  I:0x0E8F  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000001010010" then -- X"052"
					ramping_data_i <= X"0E8F"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.19 (Time us:1.160) cnt:87(0x057)  I:0x0DEC  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001010111" then -- X"057"
					ramping_data_i <= X"0DEC"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.20 (Time us:1.227) cnt:92(0x05C)  I:0x0D48  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001011100" then -- X"05C"
					ramping_data_i <= X"0D48"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.21 (Time us:1.293) cnt:97(0x061)  I:0x0CA5  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001100001" then -- X"061"
					ramping_data_i <= X"0CA5"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.22 (Time us:1.360) cnt:102(0x066) I:0x0C01  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001100110" then -- X"066"
					ramping_data_i <= X"0C01"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.23 (Time us:1.427) cnt:107(0x06B) I:0x0B5E  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000001101011" then -- X"06B"
					ramping_data_i <= X"0B5E"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.24 (Time us:1.493) cnt:112(0x070) I:0x0AD6  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001110000" then -- X"070"
					ramping_data_i <= X"0AD6"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.25 (Time us:1.560) cnt:117(0x075) I:0x0A4E  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001110101" then -- X"075"
					ramping_data_i <= X"0A4E"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.26 (Time us:1.627) cnt:122(0x07A) I:0x09C5  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001111010" then -- X"07A"
					ramping_data_i <= X"09C5"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.27 (Time us:1.693) cnt:127(0x07F) I:0x093D  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000001111111" then -- X"07F"
					ramping_data_i <= X"093D"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.28 (Time us:1.760) cnt:132(0x084) I:0x08B5  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000010000100" then -- X"084"
					ramping_data_i <= X"08B5"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.29 (Time us:1.827) cnt:137(0x089) I:0x083A  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000010001001" then -- X"089"
					ramping_data_i <= X"083A"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.30 (Time us:1.893) cnt:142(0x08E) I:0x07C0  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000010001110" then -- X"08E"
					ramping_data_i <= X"07C0"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.31 (Time us:1.960) cnt:147(0x093) I:0x0745  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000010010011" then -- X"093"
					ramping_data_i <= X"0745"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.32 (Time us:2.027) cnt:152(0x098) I:0x06CB  Q:0x1CEB  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000010011000" then -- X"098"
					ramping_data_i <= X"06CB"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.33 (Time us:2.093) cnt:157(0x09D) I:0x0650  Q:0x1CEB
				elsif ramping_cnt(15 downto 0) = "0000000010011101" then -- X"09D"
					ramping_data_i <= X"0650"; -- I data
					ramping_data_q <= X"1CEB"; -- Q data
--No.34 (Time us:2.160) cnt:162(0x0A2) I:0x0635  Q:0x1D14  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000010100010" then -- X"0A2"
					ramping_data_i <= X"0635"; -- I data
					ramping_data_q <= X"1D14"; -- Q data
--No.35 (Time us:2.227) cnt:167(0x0A7) I:0x061A  Q:0x1D3D  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000010100111" then -- X"0A7"
					ramping_data_i <= X"061A"; -- I data
					ramping_data_q <= X"1D3D"; -- Q data
--No.36 (Time us:2.293) cnt:172(0x0AC) I:0x05FE  Q:0x1D65  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000010101100" then -- X"0AC"
					ramping_data_i <= X"05FE"; -- I data
					ramping_data_q <= X"1D65"; -- Q data
--No.37 (Time us:2.360) cnt:177(0x0B1) I:0x05E3  Q:0x1D8E  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000010110001" then -- X"0B1"
					ramping_data_i <= X"05E3"; -- I data
					ramping_data_q <= X"1D8E"; -- Q data
--No.38 (Time us:2.427) cnt:182(0x0B6) I:0x05C8  Q:0x1DB7
				elsif ramping_cnt(15 downto 0) = "0000000010110110" then -- X"0B6"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1DB7"; -- Q data
--No.39 (Time us:2.493) cnt:187(0x0BB) I:0x05C8  Q:0x1DCF  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000010111011" then -- X"0BB"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1DCF"; -- Q data
--No.40 (Time us:2.560) cnt:192(0x0C0) I:0x05C8  Q:0x1DE7  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011000000" then -- X"0C0"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1DE7"; -- Q data
--No.41 (Time us:2.627) cnt:197(0x0C5) I:0x05C8  Q:0x1DFE  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011000101" then -- X"0C5"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1DFE"; -- Q data
--No.42 (Time us:2.693) cnt:202(0x0CA) I:0x05C8  Q:0x1E16  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011001010" then -- X"0CA"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1E16"; -- Q data
--No.43 (Time us:2.760) cnt:207(0x0CF) I:0x05C8  Q:0x1E2E  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011001111" then -- X"0CF"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1E2E"; -- Q data
--No.44 (Time us:2.827) cnt:212(0x0D4) I:0x05C8  Q:0x1E46  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011010100" then -- X"0D4"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1E46"; -- Q data
--No.45 (Time us:2.893) cnt:217(0x0D9) I:0x05C8  Q:0x1E5E  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011011001" then -- X"0D9"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1E5E"; -- Q data
--No.46 (Time us:2.960) cnt:222(0x0DE) I:0x05C8  Q:0x1E75  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011011110" then -- X"0DE"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1E75"; -- Q data
--No.47 (Time us:3.027) cnt:227(0x0E3) I:0x05C8  Q:0x1E8D  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011100011" then -- X"0E3"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1E8D"; -- Q data
--No.48 (Time us:3.093) cnt:232(0x0E8) I:0x05C8  Q:0x1EA5
				elsif ramping_cnt(15 downto 0) = "0000000011101000" then -- X"0E8"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1EA5"; -- Q data
--No.49 (Time us:3.160) cnt:237(0x0ED) I:0x05C8  Q:0x1EAF  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011101101" then -- X"0ED"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1EAF"; -- Q data
--No.50 (Time us:3.227) cnt:242(0x0F2) I:0x05C8  Q:0x1EB9  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011110010" then -- X"0F2"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1EB9"; -- Q data
--No.51 (Time us:3.293) cnt:247(0x0F7) I:0x05C8  Q:0x1EC4  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011110111" then -- X"0F7"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1EC4"; -- Q data
--No.52 (Time us:3.360) cnt:252(0x0FC) I:0x05C8  Q:0x1ECE  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000011111100" then -- X"0FC"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1ECE"; -- Q data
--No.53 (Time us:3.427) cnt:257(0x101) I:0x05C8  Q:0x1ED8  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000100000001" then -- X"101"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1ED8"; -- Q data
--No.54 (Time us:3.493) cnt:262(0x106) I:0x05C8  Q:0x1EE2  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000100000110" then -- X"106"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1EE2"; -- Q data
--No.55 (Time us:3.560) cnt:267(0x10B) I:0x05C8  Q:0x1EEC  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000100001011" then -- X"10B"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1EEC"; -- Q data
--No.56 (Time us:3.627) cnt:272(0x110) I:0x05C8  Q:0x1EF7  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000100010000" then -- X"110"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1EF7"; -- Q data
--No.57 (Time us:3.693) cnt:277(0x115) I:0x05C8  Q:0x1F01  (new, interpolated)
				elsif ramping_cnt(15 downto 0) = "0000000100010101" then -- X"115"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1F01"; -- Q data
--No.58 (Time us:3.760) cnt:282(0x11A) I:0x05C8  Q:0x1F0B
				elsif ramping_cnt(15 downto 0) = "0000000100011010" then -- X"11A"
					ramping_data_i <= X"05C8"; -- I data
					ramping_data_q <= X"1F0B"; -- Q data
				end if;		
		end if;
	end process;

	process(RSTn_I, ramping_st, pll_75m_clk) 
	begin
		if RSTn_I = '0' or ramping_st = '1' then   -- X"0000"
--			ramping_data <= X"1C63"; -- rising I data	Excelitas
			ramping_data <= X"1CA7"; -- rising I data	Phlux
		elsif pll_75m_clk'event and pll_75m_clk = '1' then	
			if NIOSREG_GI.dac_iq_sel = '0' then
				if ramping_cnt(0) = '1' then 
					ramping_data <= ramping_data_i; -- rising I data
				else
					ramping_data <= ramping_data_q; -- rising Q data
				end if;	
			else	
				if ramping_cnt(0) = '1' then 
					ramping_data <= NIOSREG_GI.dac_iq_data(15 downto 0); -- rising I data
				else
					ramping_data <= NIOSREG_GI.dac_iq_data(31 downto 16); -- rising Q data
				end if;	
			end if;
		end if;
	end process;
	
	process(RSTn_I, pll_75m_clk) 
	begin
		if RSTn_I = '0' then
			ramping_clk <= '0';
		elsif pll_75m_clk'event and pll_75m_clk = '0' then				
			if ramping_cnt(0) = '0' then -- rising ramping I data 
				ramping_clk <= '1';
			else                         -- falling ramping Q data 	 			
				ramping_clk <= '0';
			end if;	
			
		end if;
	end process;
	

		
  BND_TEST_GO.dac_db <= ramping_data(13 downto 0);
  BND_TEST_GO.dac_dclkio <= ramping_clk;
  
  
  
  
--   ramping_data <= ramping_i_data when pll_75m_clk = '0'
--                else ramping_q_data;
--   BND_TEST_GO.dac_db     <= ramping_data;
--   BND_TEST_GO.dac_dclkio <= pll_75m_clk;  -- now safe, because I/Q are always valid


	
end behave ;
