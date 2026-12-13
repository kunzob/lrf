--  Register block
library ieee ;
use ieee.std_logic_1164.all ;
use ieee.std_logic_arith.all ;
use ieee.std_logic_unsigned.all ; 
use ieee.numeric_std.all;
use work.pkg_rpb.all;
  
entity niosreg_block is
port(
  RSTn_I      : in  std_logic ;
  CLK_GI      : in  CLK_form ;
  NIOSREG_GO  : out  NIOSREG_Form ;
  NIOSCPU_GI  : in  NIOSCPU_form ;
  I2CRES_GI   : in  I2CRES_form ;
  TOPSIG_GI   : in  TOPSIG_Form ;
  BND_TEST_GI : in  BND_TEST_Form ;
  TEST_SIG_GI : in  TEST_SIG_Form ;
  AD_SPI_IF_GI   : in  AD_SPI_IF_Form ;
  SPI_IF_GI   : in  SPI_IF_Form ;
  T_SPI_IF_GI : in  T_SPI_IF_Form ;
  TEST_O      : out  std_logic_vector(3 downto 0)   
);
end niosreg_block ;

architecture behave of niosreg_block is
  component bp_reset_with_fail is
  generic(
    FAIL_CNT_VALUE  : in  integer := 60000 ;  -- 120-second
    RESET_PERIOD    : in  integer := 500    -- 1-second
  );
  port(
    BP_FAIL_O      : out  std_logic ;    -- Active "H"
    BP_RESETn_O    : out  std_logic ;    -- Active "L"
    RSTn_I         : in  std_logic ;    -- Global reset generate by FPGA counter only...
    CLOCKS_I       : in  CLK_Form  ;
    LIVE_TRIG_I    : in  std_logic ;    -- Periodic Trigger
    LIVE_EN_I      : in  std_logic ;    -- Watchdog Enable
    EXTERNAL_RST_I : in  std_logic    -- Active "H"
    );
  end component ;
  
  signal wd_trig_v                      : std_logic_vector(31 downto 0) ;                                                              
  signal init_done_v                    : std_logic_vector(31 downto 0) ;
  signal live_en                        : std_logic ;
  signal live_trig                      : std_logic ;
  signal bp_fail                        : std_logic ;
  signal bp_rst_n                       : std_logic ;
  signal rd_data_v                      : std_logic_vector(31 downto 0) ;
  signal ext_reset                      : std_logic ;
  signal i2c_wrdata_v                   : std_logic_vector(15 downto 0); 
  
  signal i2c_wrdata_v2                  : std_logic_vector(7 downto 0); 
  signal i2c_rw_sel                     : std_logic_vector(7 downto 0); 
--  signal BND_TYPE                       : std_logic_vector(3 downto 0) ;
--  signal HZ_TYPE                       : std_logic_vector(3 downto 0) ;

  signal bnd_add_v          			: std_logic_vector(3 downto 0);	  
  signal dpram_rd_hadd_v               : std_logic_vector(7 downto 0) ;
  signal dpram_rd_ladd_v               : std_logic_vector(8 downto 0) ;
  
  signal test_start_reg    : std_logic;	
  signal hz_type_reg_v      : std_logic_vector(7 downto 0);	
  signal test_start_reg_v    : std_logic;	
  signal test_start_reg_d    : std_logic_vector(15 downto 0);	
  signal clr_start_reg    : std_logic;	
  signal clr_start_reg_v   : std_logic;	
  signal clr_start_reg_d    : std_logic_vector(5 downto 0);	
		
  signal pwr_save_reg_v      : std_logic_vector(31 downto 0);		
		
  component dpram_a15d32 is  
  port(
		aclr		: IN STD_LOGIC  := '0';
		clock		: IN STD_LOGIC  := '1';
		data		: IN STD_LOGIC_VECTOR (31 DOWNTO 0);
		rdaddress	: IN STD_LOGIC_VECTOR (14 DOWNTO 0);
		rden		: IN STD_LOGIC  := '1';
		wraddress	: IN STD_LOGIC_VECTOR (14 DOWNTO 0);
		wren		: IN STD_LOGIC  := '0';
		q			: OUT STD_LOGIC_VECTOR (31 DOWNTO 0)
	);
  end component ;

  signal dpram_a15d32_wren            : std_logic;	
  signal dpram_wraddress             : std_logic_vector(14 downto 0);	
  signal dpram_wr_data            : std_logic_vector(31 downto 0);	
  signal dpram_a15d32_rden            : std_logic;	
  signal dpram_rdaddress              : std_logic_vector(14 downto 0);	
  signal dpram_rd_data             : std_logic_vector(31 downto 0);	
  
  component dpram_a14d32 is  
  port(
		aclr		: IN STD_LOGIC  := '0';
		clock		: IN STD_LOGIC  := '1';
		data		: IN STD_LOGIC_VECTOR (31 DOWNTO 0);
		rdaddress	: IN STD_LOGIC_VECTOR (13 DOWNTO 0);
		rden		: IN STD_LOGIC  := '1';
		wraddress	: IN STD_LOGIC_VECTOR (13 DOWNTO 0);
		wren		: IN STD_LOGIC  := '0';
		q			: OUT STD_LOGIC_VECTOR (31 DOWNTO 0)
	);
  end component ;

  signal add_dpram_a14d32_wren            : std_logic;	
  signal add_dpram_wraddress             : std_logic_vector(13 downto 0);	
  signal add_dpram_wr_data            : std_logic_vector(31 downto 0);	
  signal add_dpram_a14d32_rden            : std_logic;	
  signal add_dpram_rdaddress              : std_logic_vector(13 downto 0);	
  signal add_dpram_rd_data             : std_logic_vector(31 downto 0);	
	
  signal sel_accum_pt_hex_v            : std_logic_vector(15 downto 0);	-- 12 ~ 0

  signal led_reg_v            : std_logic_vector(3 downto 0);	-- 12 ~ 0
  signal spi_start_reg_v           : std_logic;	
  signal tspi_start_reg_v           : std_logic;	
  signal ad_spi_start_reg_v           : std_logic;	
  signal spi_if_reg_v        : std_logic_vector(31 downto 0);
  signal t_spi_if_reg_v        : std_logic_vector(31 downto 0);
  signal ad_spi_if_reg_v        : std_logic_vector(31 downto 0);
  signal ac_dpram_rd_add_v	: std_logic_vector(12 downto 0);
  signal ac_dpram_rd_en      : std_logic;		
--  signal ac_dpram_2p_add_v	: std_logic_vector(12 downto 0);
--  signal ac_dpram_2p_rd_en      : std_logic;		
--  signal ac_dpram_2p_wr_en      : std_logic;		
--  signal ac_dpram_2p_data_v      : std_logic_vector(31 downto 0);		
  

  signal test_slot_reg_v	: std_logic_vector(15 downto 0);
  signal test_slot_ing_reg_v	: std_logic;
--  signal test_phase_reg_v      : std_logic_vector(1 downto 0);	
  signal txm_continus_v     : std_logic;	
  signal txm_stop_v    : std_logic;	
  signal det_clr_reg_v      : std_logic;

--  signal pdown_reg_v       : std_logic;	
  signal txm_rst_reg_v     : std_logic;	
  signal l_lock_reg_v      : std_logic;	

--260427  signal txm_init_time_test_v	  : std_logic_vector(3 downto 0);

  signal txm_uart_start_v : std_logic_vector(7 downto 0);
  signal lpbk_sqc_reg_v : std_logic_vector(31 downto 0);
  signal pls_80ms_test_done   : std_logic;	
  signal spi_sel_reg_v  : std_logic_vector(15 downto 0);
  signal offset_adc : std_logic_vector(3 downto 0);
  signal offset_cnt : std_logic_vector(7 downto 0);
  signal rng_st : std_logic_vector(19 downto 0);
  signal rng_end : std_logic_vector(19 downto 0);
--260427  signal rng_list_cnt : std_logic_vector(7 downto 0);
  signal pls_80ms_test_mask    : std_logic;	
  signal bd_rst_reg_v   : std_logic;
  signal txm_stop_cnt           : integer range 0 to 4 ;  -- 261214
  signal pls_80ms_test_done_cnt : integer range 0 to 4 ;  -- 261214
  signal bnd_status_s, sig_status_s : std_logic_vector(31 downto 0); -- 261214
  signal lsr_point_s : std_logic_vector(3 downto 0); -- 261214
  signal p80_time_s  : std_logic; -- 261214
  signal nios_rstn  : std_logic;	
  signal rxm_rampping_mask_reg_v : std_logic_vector(31 downto 0);
  signal rxm_dac_rstn  : std_logic;
  signal sw_shutdown 	: std_logic;
  signal rxm_clk_sel 	: std_logic_vector(1 downto 0);
  signal rxm_nios_trg 	: std_logic;
  
-- rom

  component rom_a12_d12 is  
  port(
		address		: IN STD_LOGIC_VECTOR (11 DOWNTO 0);
		clock		: IN STD_LOGIC  := '1';
		rden		: IN STD_LOGIC  := '1';
		q		: OUT STD_LOGIC_VECTOR (11 DOWNTO 0)
	);
  end component ;
  signal rom_rdaddress  : std_logic_vector(11 downto 0);
  signal rom_rden   	: std_logic;
  signal rom_rd_data  	: std_logic_vector(11 downto 0);	
  signal rom_read_cfg	: std_logic;

--imsi 

  signal dac_iq_sel       : std_logic;
  signal dac_iq_data       : std_logic_vector(31 downto 0);
  
 signal rs422_232_reg : std_logic_vector(4 downto 0);
 signal diag_control : std_logic_vector(1 downto 0);
 signal completion_legacy_mode : std_logic;
 signal nios_init_uart_bf : std_logic; -- 261210 boot timing LED
 signal nios_init_uart_af : std_logic; -- 261210 boot timing LED
begin
  -- 261214 timing fix: P0-domain status read by the Nios, synchronized to
  -- the 50 MHz bus clock (multi-bit values only update when stable).
  sync_bnd_status : entity work.status_sync generic map(W=>32) port map(CLK=>CLK_GI.main, RST_N=>RSTn_I, D=>BND_TEST_GI.test_status, Q=>bnd_status_s);
  sync_sig_status : entity work.status_sync generic map(W=>32) port map(CLK=>CLK_GI.main, RST_N=>RSTn_I, D=>TEST_SIG_GI.test_status, Q=>sig_status_s);
  sync_lsr_point  : entity work.status_sync generic map(W=>4)  port map(CLK=>CLK_GI.main, RST_N=>RSTn_I, D=>BND_TEST_GI.lsr_trg_point, Q=>lsr_point_s);
  sync_p80_time   : entity work.sync_bit port map(CLK=>CLK_GI.main, RST_N=>RSTn_I, D=>BND_TEST_GI.pls_80ms_test_time, Q=>p80_time_s);
 NIOSREG_GO.RS422_232_SHDNN <= rs422_232_reg(4);
 NIOSREG_GO.RS422_232_SLEWN <= rs422_232_reg(3);
 NIOSREG_GO.RS422_232_TDTX_TERM <= rs422_232_reg(2);
 NIOSREG_GO.RS422_232_TERM <= rs422_232_reg(1);
 NIOSREG_GO.RS422_232_FULLN <= rs422_232_reg(0);
 NIOSREG_GO.diag_control <= diag_control;
 NIOSREG_GO.completion_legacy_mode <= completion_legacy_mode;
  TEST_O   <= "0000";  
  bp_fail  <= '0';     

  NIOSREG_GO.bp_rst_n       <=  nios_rstn; 
  NIOSREG_GO.bp_fail        <=  bp_fail ;

  NIOSREG_GO.i2c_csn        <=  '0'  when NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v = X"0040" else '1' ;
  NIOSREG_GO.i2c_rw_sel     <=  i2c_rw_sel ;  
  NIOSREG_GO.i2c_wrdata_v   <=  i2c_wrdata_v ;  
  NIOSREG_GO.i2c_wrdata_v2  <=  i2c_wrdata_v2 ;  
  NIOSREG_GO.rd_data_v      <=  rd_data_v ;  
  NIOSREG_GO.init_done_v    <=  init_done_v (7 downto 0) ;
  NIOSREG_GO.lpbk_sqc_reg_v   <=  lpbk_sqc_reg_v ;
--260427  NIOSREG_GO.spi_sel_reg_v <= spi_sel_reg_v;
  
  NIOSREG_GO.hz_type_reg_v <= hz_type_reg_v;
  NIOSREG_GO.txm_stop_v <= txm_stop_v ;
  NIOSREG_GO.txm_continus_v <= txm_continus_v ;
  NIOSREG_GO.test_start_reg_v <= test_start_reg_v;
  NIOSREG_GO.clr_start_reg_v <= clr_start_reg_v;
  NIOSREG_GO.pwr_save_reg_v  <= pwr_save_reg_v;
  NIOSREG_GO.pwr_txm_5v_v  <= pwr_save_reg_v(12);
  NIOSREG_GO.pwr_ru_5v_v  <= pwr_save_reg_v(8);
  NIOSREG_GO.pwr_ru_3_3v_v  <= pwr_save_reg_v(4);
  NIOSREG_GO.pwr_fpga_save  <= pwr_save_reg_v(0);
  NIOSREG_GO.spi_start_reg_v <= spi_start_reg_v;
  NIOSREG_GO.tspi_start_reg_v <= tspi_start_reg_v;
  NIOSREG_GO.ad_spi_start_reg_v <= ad_spi_start_reg_v;
  NIOSREG_GO.spi_if_reg_v <= spi_if_reg_v;
  NIOSREG_GO.t_spi_if_reg_v <= t_spi_if_reg_v;
  NIOSREG_GO.ad_spi_if_reg_v <= ad_spi_if_reg_v;
  
  NIOSREG_GO.ac_dpram_rd_add_v  <= ac_dpram_rd_add_v ;
  NIOSREG_GO.ac_dpram_rd_en <= ac_dpram_rd_en;

--  NIOSREG_GO.ac_dpram_2p_add_v  <= ac_dpram_2p_add_v ;
--  NIOSREG_GO.ac_dpram_2p_rd_en <= ac_dpram_2p_rd_en;  
--  NIOSREG_GO.ac_dpram_2p_wr_en <= ac_dpram_2p_wr_en;  
--  NIOSREG_GO.ac_dpram_2p_data_v <= ac_dpram_2p_data_v;
  
  NIOSREG_GO.test_slot_ing_reg_v  <= test_slot_ing_reg_v ;
  NIOSREG_GO.test_slot_reg_v  <= test_slot_reg_v ;
--  NIOSREG_GO.test_phase_reg_v <= test_phase_reg_v;
  
  NIOSREG_GO.det_clr_reg_v <= det_clr_reg_v;
  
--  NIOSREG_GO.iadc_reg_v     <= iadc_reg_v    ;
--  NIOSREG_GO.pdown_reg_v    <= pdown_reg_v   ;
  NIOSREG_GO.txm_rst_reg_v  <= txm_rst_reg_v ;
  NIOSREG_GO.l_lock_reg_v   <= l_lock_reg_v  ;
--260427  NIOSREG_GO.txm_init_time_test_v  <= txm_init_time_test_v  ;
  NIOSREG_GO.pls_80ms_test_done <= pls_80ms_test_done ; 
  NIOSREG_GO.pls_80ms_test_mask <= pls_80ms_test_mask;
  NIOSREG_GO.rxm_rampping_mask <= rxm_rampping_mask_reg_v(0);
  NIOSREG_GO.rxm_dac_rstn <= rxm_dac_rstn;
  NIOSREG_GO.sw_shutdown <= sw_shutdown; -- active '0' --0508 add
  NIOSREG_GO.rxm_clk_sel <= rxm_clk_sel;
  NIOSREG_GO.rxm_nios_trg <= rxm_nios_trg;



  NIOSREG_GO.dac_iq_sel  <=  dac_iq_sel;
  NIOSREG_GO.dac_iq_data  <=  dac_iq_data;
  NIOSREG_GO.nios_init_uart_bf <= nios_init_uart_bf; -- 261210
  NIOSREG_GO.nios_init_uart_af <= nios_init_uart_af; -- 261210

  
-- access selection signal

-- accumulation buffer #1 0x2000 ~ 0x3fff 
  -- 261214: stays combinational on purpose. The 75 MHz histogram RAM has a
  -- 2-clock read latency, and the read must finish inside the NP slave's
  -- 60 ns read window; a register here would not leave enough time.
  -- cdc_sync.sdc bounds this path. The RAM write-address mux no longer
  -- depends on this decode (bnd_test_block selects on transfer busy).
  process(NIOSCPU_GI)
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.rd_n = '0' and NIOSCPU_GI.addr_v(15 downto 13) = "001" then -- 0x2000 ~
      ac_dpram_rd_add_v <= NIOSCPU_GI.addr_v(12 downto 0);
	  ac_dpram_rd_en <= '1';
    else
      ac_dpram_rd_add_v  <=  (others => '0') ;
	  ac_dpram_rd_en <= '0';
    end if;
  end process;

-- multi buffer #1 0x4000 ~ 0x7fff 
--  ac_dpram_2p_add_v <= NIOSCPU_GI.addr_v(12 downto 0);	  
--  process(NIOSCPU_GI)  -- read select
--  begin
--    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.rd_n = '0' and NIOSCPU_GI.addr_v(15 downto 13) = "010" then 
--	  ac_dpram_2p_rd_en <= '1';
--    else
--	  ac_dpram_2p_rd_en <= '0';
--    end if;
--  end process;  
--  process(NIOSCPU_GI)    -- write select
--  begin
--    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 13) = "010" then
--	  ac_dpram_2p_wr_en <= '1';
--    else
--	  ac_dpram_2p_wr_en <= '0';
--    end if;
--  end process;

  -- 261214 timing fix: registered decode. It was combinational from the
  -- Avalon bus and could glitch onto the global reset. Same width, 1 clock later.
  process(RSTn_I, CLK_GI.main)
  begin
    if RSTn_I = '0' then
      bd_rst_reg_v <= '1' ;
    elsif rising_edge(CLK_GI.main) then
      if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"dead" then
        bd_rst_reg_v <= '0' ;
      else
        bd_rst_reg_v <= '1' ;
      end if;
    end if;
  end process;
  nios_rstn <= bd_rst_reg_v;
  
----------------------------------------------------------------------------------------------------------------------


  
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"0012" then
--	  if NIOSCPU_GI.wr_data_v(15 downto 0) = X"A5A5" then
		test_start_reg <= '1' ;
--	  end if;
    else
      test_start_reg  <=  '0' ;
    end if;
  end process;  
  process(RSTn_I, test_start_reg, CLK_GI.main)
  begin
    if RSTn_I = '0' or nios_rstn = '0' then
	  test_start_reg_v <= '0' ;
	  test_start_reg_d <= (others => '1') ;
    elsif rising_edge(CLK_GI.main) then
		if test_start_reg = '1' then
			test_start_reg_d <= (others => '0') ;
		else 
			test_start_reg_d(0) <= '1';
			test_start_reg_d(15 downto 1) <= test_start_reg_d(14 downto 0);
		end if;
		test_start_reg_v <= test_start_reg_d(4) and not(test_start_reg_d(9)); -- 100 nsec (20 nsec x 5)
    end if;
  end process;
  
  -- 261214 timing fix: registered decode, held for at least 5 clocks (100 ns)
  -- so the 37.5 MHz acquisition domain can synchronize it.
  process(RSTn_I, CLK_GI.main)
  begin
    if RSTn_I = '0' or nios_rstn = '0' then
      txm_stop_v   <= '0' ;
      txm_stop_cnt <= 0 ;
    elsif rising_edge(CLK_GI.main) then
      if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"0013" then
        txm_stop_v   <= '1' ;
        txm_stop_cnt <= 4 ;
      elsif txm_stop_cnt /= 0 then
        txm_stop_v   <= '1' ;
        txm_stop_cnt <= txm_stop_cnt - 1 ;
      else
        txm_stop_v   <= '0' ;
      end if;
    end if;
  end process;
  
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"0014" then
--	  if NIOSCPU_GI.wr_data_v(15 downto 0) = X"A5A5" then
		clr_start_reg <= '1' ;
--	  end if;
    else
      clr_start_reg  <=  '0' ;
    end if;
  end process;    
  process(RSTn_I, clr_start_reg, CLK_GI.main)
  begin
    if RSTn_I = '0' or nios_rstn = '0' then
	  clr_start_reg_d <= (others => '1') ;
    elsif rising_edge(CLK_GI.main) then
		if  clr_start_reg = '1' then
			clr_start_reg_d <= (others => '0') ;
		else 
			clr_start_reg_d(0) <= '1';
			clr_start_reg_d(5 downto 1) <= clr_start_reg_d(4 downto 0);
		end if;
    end if;
  end process;
  clr_start_reg_v <= clr_start_reg_d(0) and not(clr_start_reg_d(5)); -- 100 nsec (20 nsec x 5)
  
-- 80ms 
  -- 261214 timing fix: registered decode, held for at least 5 clocks (100 ns).
  process(RSTn_I, CLK_GI.main)
  begin
    if RSTn_I = '0' or nios_rstn = '0' then
      pls_80ms_test_done     <= '0' ;
      pls_80ms_test_done_cnt <= 0 ;
    elsif rising_edge(CLK_GI.main) then
      if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"0023" then
        pls_80ms_test_done     <= '1' ;
        pls_80ms_test_done_cnt <= 4 ;
      elsif pls_80ms_test_done_cnt /= 0 then
        pls_80ms_test_done     <= '1' ;
        pls_80ms_test_done_cnt <= pls_80ms_test_done_cnt - 1 ;
      else
        pls_80ms_test_done     <= '0' ;
      end if;
    end if;
  end process;
  
  -- ad spi if access
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"0036" then
      ad_spi_start_reg_v <= '1' ;
    else
      ad_spi_start_reg_v <= '0' ;
    end if;
  end process;  

-- spi if access
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"0038" then
      spi_start_reg_v <= '1' ;
    else
      spi_start_reg_v <= '0' ;
    end if;
  end process;  


  
-- t spi if access
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"003a" then
      tspi_start_reg_v <= '1' ;
    else
      tspi_start_reg_v <= '0' ;
    end if;
  end process;  

-- t spi if access
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"003f" then
      rxm_dac_rstn <= '0' ;
    else
      rxm_dac_rstn <= '1' ;
    end if;
  end process;  

  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"0071" then
      rxm_nios_trg <= '0' ;
    else
      rxm_nios_trg <= '1' ;
    end if;
  end process;  
  
  
-->  Write block		
  process(RSTn_I, CLK_GI.main)
  begin
    if RSTn_I = '0' or nios_rstn = '0' then
 rs422_232_reg <= "11110";
 diag_control <= "00";
 completion_legacy_mode <= '0';
      wd_trig_v      <=  (others => '0') ;
      i2c_wrdata_v     <=  (others => '0') ;
      init_done_v      <=  (others => '0') ;
	  
	  dpram_rd_hadd_v      <=  (others => '0') ;
	  bnd_add_v     <=  (others => '0') ;
	  
	  hz_type_reg_v        <=  X"a1" ;	
	  txm_continus_v    <= '0';
	  pwr_save_reg_v <=  X"00000001"; --(others => '0') ;
	  ad_spi_if_reg_v <=  (others => '0') ;
	  spi_if_reg_v <=  (others => '0') ;
	  t_spi_if_reg_v <=  (others => '0') ;
	  test_slot_ing_reg_v <= '0';
--	  test_phase_reg_v <= "11";
	  test_slot_reg_v <= X"000c";
	  
--	  iadc_reg_v <= '0';
--	  pdown_reg_v <= '0';
	  txm_rst_reg_v <= '1';
	  l_lock_reg_v <= '0';
--	  txm_init_time_test_v <= X"0";
	  txm_uart_start_v <= X"00";
	  
	  lpbk_sqc_reg_v <= X"0c000000"; --"0000101000000000";
	  pls_80ms_test_mask <= '1';
--260427	  spi_sel_reg_v <= X"A5A5"; 
	  offset_adc <= X"a";
	  offset_cnt <= X"00";
	  rng_st <= X"00010";
	  rng_end <= X"15000";
--260427	  rng_list_cnt <= X"10";
	  rxm_rampping_mask_reg_v <=  X"00000001"; -- (others => '0') ;  -- 260502 add mask
	  sw_shutdown <= '1';
--	  rxm_clk_sel <= "01" ; -- 37.5MHz
	  rxm_clk_sel <= "10" ; -- 75.5MHz
--	  rxm_clk_sel <= "11" ; -- 150.5MHz
	  rom_read_cfg <= '0'; -- imsi
	  dac_iq_data <= X"11C02060" ;
	  dac_iq_sel <= '0'; -- '0' ramping value, '1' 66 fix value
	  nios_init_uart_bf <= '0'; -- 261210
	  nios_init_uart_af <= '0'; -- 261210
	  
    elsif rising_edge(CLK_GI.main) then
		if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' then 
			if NIOSCPU_GI.addr_v(15) = '0' then
				if NIOSCPU_GI.addr_v(14) = '0' then
					case NIOSCPU_GI.addr_v(11 downto 0) is
					
						when X"072" => rs422_232_reg <= NIOSCPU_GI.wr_data_v(4 downto 0);
                        when X"07A" => nios_init_uart_af <= NIOSCPU_GI.wr_data_v(0); -- 261210
                        when X"07B" => nios_init_uart_bf <= NIOSCPU_GI.wr_data_v(0); -- 261210
                        when X"07F" => completion_legacy_mode <= NIOSCPU_GI.wr_data_v(0);
                        when X"080" => diag_control <= NIOSCPU_GI.wr_data_v(1 downto 0);
						when X"010"  =>  pwr_save_reg_v         <=  NIOSCPU_GI.wr_data_v; --(0) ; 
						when X"011"  =>  hz_type_reg_v        <=  NIOSCPU_GI.wr_data_v(7 downto 0) ; 
										txm_continus_v   <=  NIOSCPU_GI.wr_data_v(8);
					
						when X"018"  =>  test_slot_ing_reg_v   <=  NIOSCPU_GI.wr_data_v(0) ; -- 0 off, 1 on
						when X"019"  =>  test_slot_reg_v <=  NIOSCPU_GI.wr_data_v(15 downto 0) ; -- 0~3a97
--						when X"01a"  =>  test_phase_reg_v <=  NIOSCPU_GI.wr_data_v(1 downto 0) ; -- 0~3a97
						when X"01c"  =>  lpbk_sqc_reg_v  <=  NIOSCPU_GI.wr_data_v ;
						
						
						when X"022"  =>  pls_80ms_test_mask         <=  NIOSCPU_GI.wr_data_v(0) ; -- 0 auto send, 1 stop
--						when X"023"  =>  pls_80ms_test_done <=  NIOSCPU_GI.wr_data_v(0) ;				
					
						when X"028"  =>  offset_adc <=  NIOSCPU_GI.wr_data_v(3 downto 0) ;				
						when X"029"  =>  offset_cnt <=  NIOSCPU_GI.wr_data_v(7 downto 0) ;				
						when X"02a"  =>  rng_st <=  NIOSCPU_GI.wr_data_v(19 downto 0) ;				
						when X"02b"  =>  rng_end <=  NIOSCPU_GI.wr_data_v(19 downto 0) ;				
--260427				when X"01a"  =>  rng_list_cnt <=  NIOSCPU_GI.wr_data_v(7 downto 0) ;				
					
						when X"030"  =>  txm_uart_start_v   <=  NIOSCPU_GI.wr_data_v(7 downto 0) ; -- 0x79	
						
--						when X"032"  =>  pdown_reg_v   <=  NIOSCPU_GI.wr_data_v(0) ; 
						when X"033"  =>  txm_rst_reg_v <=  NIOSCPU_GI.wr_data_v(0) ; 
						when X"034"  =>  l_lock_reg_v  <=  NIOSCPU_GI.wr_data_v(0) ; 	
--260427				when X"035"  =>  txm_init_time_test_v   <=  NIOSCPU_GI.wr_data_v(3 downto 0) ; -- 0 off, 1 on					
											
--260427				when X"015"  =>  spi_sel_reg_v <=  NIOSCPU_GI.wr_data_v(15 downto 0) ;						
						when X"036"  =>  ad_spi_if_reg_v <=  NIOSCPU_GI.wr_data_v ; 
						
						when X"038"  =>  spi_if_reg_v <=  NIOSCPU_GI.wr_data_v ; 
--						when X"039"  =>  rd_data_v <=  SPI_IF_GI.spi_if_bk_reg_v ;						
						when X"03a"  =>  t_spi_if_reg_v <=  NIOSCPU_GI.wr_data_v ; 
--						when X"03b"  =>  rd_data_v <=  T_SPI_IF_GI.spi_if_bk_reg_v ;
--						when X"03c"  =>  rd_data_v <=  X"0000000" & "000" & TOPSIG_GI.ipm_adc ;					
						when X"03d"  =>  rxm_rampping_mask_reg_v <=  NIOSCPU_GI.wr_data_v ; 
--						when X"03f"  =>  rxm_dac reset

					
						when X"040"  =>  i2c_wrdata_v      <=  NIOSCPU_GI.wr_data_v(15 downto 0) ; -- 70 to 30								
						
						when X"044"  =>  i2c_wrdata_v2     <=  NIOSCPU_GI.wr_data_v(7 downto 0) ;   
						when X"045"  =>  i2c_rw_sel        <=  NIOSCPU_GI.wr_data_v(7 downto 0) ; 	

						when X"050"  =>  sw_shutdown     <=  NIOSCPU_GI.wr_data_v(0) ; 		
						when X"060"  => rom_read_cfg   <=  NIOSCPU_GI.wr_data_v(0) ; 	
						when X"065"  => dac_iq_sel  <=  NIOSCPU_GI.wr_data_v(0) ; 	
						when X"066"  => dac_iq_data   <=  NIOSCPU_GI.wr_data_v ; 	
						
						when X"070"  =>  rxm_clk_sel	  <=  NIOSCPU_GI.wr_data_v(1 downto 0) ;   					
										
						when others    =>  null ;
					end case;
				else
					add_dpram_wr_data <=  NIOSCPU_GI.wr_data_v ; 
						
				end if;
			else
				dpram_wr_data <=  NIOSCPU_GI.wr_data_v ; 
			end if;
		end if;
    end if;
  end process;
  
--> Read block
--  process(NIOSCPU_GI, TOPSIG_GI, I2CRES_GI)  -- commented 161116
  process(NIOSCPU_GI, TOPSIG_GI, I2CRES_GI, BND_TEST_GI, completion_legacy_mode, bnd_status_s, sig_status_s, lsr_point_s, p80_time_s) -- 261116, 261214
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.rd_n = '0' then 
		if NIOSCPU_GI.addr_v(15) = '0' then
			if NIOSCPU_GI.addr_v(14) = '0' then
				if NIOSCPU_GI.addr_v(13) = '0' then
					case NIOSCPU_GI.addr_v(11 downto 0) is
						when X"072" => rd_data_v <= X"000000" & "000" & rs422_232_reg;
                        when X"07F" => rd_data_v <= X"0000000" & "000" & completion_legacy_mode;
                        when X"080" => rd_data_v <= BND_TEST_GI.diag_words(0);
when X"081" => rd_data_v <= BND_TEST_GI.diag_words(1);
when X"082" => rd_data_v <= BND_TEST_GI.diag_words(2);
when X"083" => rd_data_v <= BND_TEST_GI.diag_words(3);
when X"084" => rd_data_v <= BND_TEST_GI.diag_words(4);
when X"085" => rd_data_v <= BND_TEST_GI.diag_words(5);
when X"086" => rd_data_v <= BND_TEST_GI.diag_words(6);
when X"087" => rd_data_v <= BND_TEST_GI.diag_words(7);
when X"088" => rd_data_v <= BND_TEST_GI.diag_words(8);
when X"089" => rd_data_v <= BND_TEST_GI.diag_words(9);
when X"08A" => rd_data_v <= BND_TEST_GI.diag_words(10);
when X"08B" => rd_data_v <= BND_TEST_GI.diag_words(11);
when X"08C" => rd_data_v <= BND_TEST_GI.diag_words(12);
when X"08D" => rd_data_v <= BND_TEST_GI.diag_words(13);
when X"08E" => rd_data_v <= BND_TEST_GI.diag_words(14);
when X"08F" => rd_data_v <= BND_TEST_GI.diag_words(15);
when X"090" => rd_data_v <= BND_TEST_GI.diag_words(16);
when X"091" => rd_data_v <= BND_TEST_GI.diag_words(17);
when X"092" => rd_data_v <= BND_TEST_GI.diag_words(18);
when X"093" => rd_data_v <= BND_TEST_GI.diag_words(19);
when X"094" => rd_data_v <= BND_TEST_GI.diag_words(20);
when X"095" => rd_data_v <= BND_TEST_GI.diag_words(21);
when X"096" => rd_data_v <= BND_TEST_GI.diag_words(22);
when X"097" => rd_data_v <= BND_TEST_GI.diag_words(23);
when X"098" => rd_data_v <= BND_TEST_GI.diag_words(24);
when X"099" => rd_data_v <= BND_TEST_GI.diag_words(25);
when X"09A" => rd_data_v <= BND_TEST_GI.diag_words(26);
when X"09B" => rd_data_v <= BND_TEST_GI.diag_words(27);
when X"09C" => rd_data_v <= BND_TEST_GI.diag_words(28);
when X"09D" => rd_data_v <= BND_TEST_GI.diag_words(29);
when X"09E" => rd_data_v <= BND_TEST_GI.diag_words(30);
when X"09F" => rd_data_v <= BND_TEST_GI.diag_words(31);
when X"0A0" => rd_data_v <= BND_TEST_GI.diag_words(32);
when X"0A1" => rd_data_v <= BND_TEST_GI.diag_words(33);
when X"0A2" => rd_data_v <= BND_TEST_GI.diag_words(34);
when X"0A3" => rd_data_v <= BND_TEST_GI.diag_words(35);
when X"0A4" => rd_data_v <= BND_TEST_GI.diag_words(36);
when X"0A5" => rd_data_v <= BND_TEST_GI.diag_words(37);
when X"0A6" => rd_data_v <= BND_TEST_GI.diag_words(38);
when X"0A7" => rd_data_v <= BND_TEST_GI.diag_words(39);
when X"0A8" => rd_data_v <= BND_TEST_GI.diag_words(40);
when X"0A9" => rd_data_v <= BND_TEST_GI.diag_words(41);
when X"0AA" => rd_data_v <= BND_TEST_GI.diag_words(42);
when X"0AB" => rd_data_v <= BND_TEST_GI.diag_words(43);
when X"0AC" => rd_data_v <= BND_TEST_GI.diag_words(44);
when X"0AD" => rd_data_v <= BND_TEST_GI.diag_words(45);
when X"0AE" => rd_data_v <= BND_TEST_GI.diag_words(46);
when X"0AF" => rd_data_v <= BND_TEST_GI.diag_words(47);
when X"0B0" => rd_data_v <= BND_TEST_GI.diag_words(48);
when X"0B1" => rd_data_v <= BND_TEST_GI.diag_words(49);
when X"0B2" => rd_data_v <= BND_TEST_GI.diag_words(50);
when X"0B3" => rd_data_v <= BND_TEST_GI.diag_words(51);
when X"0B4" => rd_data_v <= BND_TEST_GI.diag_words(52);
when X"0B5" => rd_data_v <= BND_TEST_GI.diag_words(53);
when X"0B6" => rd_data_v <= BND_TEST_GI.diag_words(54);
when X"0B7" => rd_data_v <= BND_TEST_GI.diag_words(55);
when X"0B8" => rd_data_v <= BND_TEST_GI.diag_words(56);
when X"0B9" => rd_data_v <= BND_TEST_GI.diag_words(57);
when X"0BA" => rd_data_v <= BND_TEST_GI.diag_words(58);
when X"0BB" => rd_data_v <= BND_TEST_GI.diag_words(59);
when X"0BC" => rd_data_v <= BND_TEST_GI.diag_words(60);
when X"0BD" => rd_data_v <= BND_TEST_GI.diag_words(61);
when X"0BE" => rd_data_v <= BND_TEST_GI.diag_words(62);
when X"0BF" => rd_data_v <= BND_TEST_GI.diag_words(63);
when X"0C0" => rd_data_v <= BND_TEST_GI.diag_words(64);
when X"0C1" => rd_data_v <= BND_TEST_GI.diag_words(65);
when X"0C2" => rd_data_v <= BND_TEST_GI.diag_words(66);
when X"0C3" => rd_data_v <= BND_TEST_GI.diag_words(67);
when X"0C4" => rd_data_v <= BND_TEST_GI.diag_words(68);
when X"0C5" => rd_data_v <= BND_TEST_GI.diag_words(69);
when X"0C6" => rd_data_v <= BND_TEST_GI.diag_words(70);
when X"0C7" => rd_data_v <= BND_TEST_GI.diag_words(71);
when X"0C8" => rd_data_v <= BND_TEST_GI.diag_words(72);
when X"0C9" => rd_data_v <= BND_TEST_GI.diag_words(73);
when X"0CA" => rd_data_v <= BND_TEST_GI.diag_words(74);
when X"0CB" => rd_data_v <= BND_TEST_GI.diag_words(75);

when X"000"  =>  rd_data_v <=  TOPSIG_GI.com_date_v ;  
						when X"001"  =>  rd_data_v <=  X"0000000" & TOPSIG_GI.board_info_v(19 downto 16) ;   
						when X"002"  =>  rd_data_v <=  X"0000000" & TOPSIG_GI.board_info_v(15 downto 12) ;   
						when X"003"  =>  rd_data_v <=  X"0000000" & TOPSIG_GI.board_info_v(11 downto 8) ;  
						when X"004"  =>  rd_data_v <=  X"0000000" & TOPSIG_GI.board_info_v(3 downto 0) ;  
					
						when X"010"  =>  rd_data_v <= pwr_save_reg_v; 
						when X"011"  =>  rd_data_v <= X"000000" & hz_type_reg_v; 
	--					when X"012"  =>  test start 
	--					when X"013"  =>  test stop 
	--					when X"014"  =>  accumulation data clear 
						when X"015"  =>  rd_data_v <= bnd_status_s; -- 261214 was BND_TEST_GI.test_status (P0 domain)
						when X"016"  =>  rd_data_v <= sig_status_s; -- 261214 was TEST_SIG_GI.test_status (P0 domain)
						when X"017"  =>  rd_data_v <= X"0000000" & lsr_point_s; -- 261214 was BND_TEST_GI.lsr_trg_point
					
						when X"018"  =>  rd_data_v <= X"0000000" & "000" & test_slot_ing_reg_v;
						when X"019"  =>  rd_data_v <= X"0000" & test_slot_reg_v;
--						when X"01a"  =>  rd_data_v <= X"0000000" & "00" & test_phase_reg_v;
						when X"01c"  =>  rd_data_v <= lpbk_sqc_reg_v ;
						when X"01e"  =>   rd_data_v <= X"0000000" & "000" & BND_TEST_GI.total_test_end; -- 261116
					
						when X"022"  =>  rd_data_v <= X"0000000" & "000" & pls_80ms_test_mask;
						when X"023"  =>  rd_data_v <= X"0000000" & "000" & p80_time_s; -- 261214 was BND_TEST_GI.pls_80ms_test_time							
					
						when X"028"  =>  rd_data_v <= X"0000000" & offset_adc ;
						when X"029"  =>  rd_data_v <= X"000000" & offset_cnt;
						when X"02a"  =>  rd_data_v <= X"000" & rng_st ;
						when X"02b"  =>  rd_data_v <= X"000" & rng_end;
--260427						when X"01a"  =>  rd_data_v <= X"000000" & rng_list_cnt;
					
						when X"030"  =>  rd_data_v <= X"000000" & txm_uart_start_v ; -- 0x79
--260427						when X"031"  =>  rd_data_v <= TOPSIG_GI.txm_init_cnt ; 
					
--260427						when X"015"  =>  rd_data_v <= X"0000" & spi_sel_reg_v;
					
--						when X"038"  =>  spi_if_reg_v <=  NIOSCPU_GI.wr_data_v ; 
						when X"039"  =>  rd_data_v <=  SPI_IF_GI.spi_if_bk_reg_v ;
--						when X"03a"  =>  t_spi_if_reg_v <=  NIOSCPU_GI.wr_data_v ; 						
						when X"03b"  =>  rd_data_v <=  T_SPI_IF_GI.spi_if_bk_reg_v ;
						when X"03c"  =>  rd_data_v <=  X"0000000" & "000" & TOPSIG_GI.ipm_adc ;
						when X"03d"  =>  rd_data_v <=  rxm_rampping_mask_reg_v ;
						when X"03e"  =>  rd_data_v <=  X"0000000" & "000" & TOPSIG_GI.f_ready ;  -- 261210 TXM F_READY
					
						when X"040"  =>  rd_data_v  <=  X"0000" & i2c_wrdata_v ; 
						
						when X"042"  =>  rd_data_v  <=  X"000000" & I2CRES_GI.rd_data_v ;        
						when X"043"  =>  rd_data_v  <=  X"0000000" & "00" & I2CRES_GI.fail & I2CRES_GI.busy ;    
						when X"044"  =>  rd_data_v  <=  X"000000" & i2c_wrdata_v2 ;    
--						when X"045"  =>  i2c_rw_sel        <=  NIOSCPU_GI.wr_data_v(7 downto 0) ; 



						
						when others    =>  rd_data_v  <=  (others => '0') ;
					end case;
				else 
--org					rd_data_v <= BND_TEST_GI.ac_dpram_rd_data_v;
					if rom_read_cfg = '0' then
						rd_data_v <= BND_TEST_GI.ac_dpram_rd_data_v;
					else
						rd_data_v <= X"0000" & rom_rd_data & X"0";
					end if;
				end if;
			else
				rd_data_v <= add_dpram_rd_data;
			end if;
		else
			rd_data_v  <= dpram_rd_data; 
		end if;
    else
      rd_data_v  <=  (others => '0') ;
    end if;
  end process;

  
-- Test Bundle definition

--260427	process(RSTn_I)
--260427	begin
--260427		if RSTn_I = '0' or nios_rstn = '0' then
--260427			BND_TYPE		<= "0000";
--260427		else
--260427			if HZ_TYPE = "0000" then
--260427				BND_TYPE		<= "0000";
--260427			elsif HZ_TYPE = "0001" or HZ_TYPE = "0011" then
--260427				BND_TYPE		<= "1010";
--260427			elsif HZ_TYPE = "0101" then
--260427				BND_TYPE		<= "0101";
--260427			elsif HZ_TYPE = "1010" then
--260427				BND_TYPE		<= "0001";
--260427			else
--260427				BND_TYPE		<= "0000";
--260427			end if;
--260427		end if;
--260427	end process;

--    NIOSREG_GO.bnd_type       <=  BND_TYPE ;


---------------------------------------------------------------------

-- Multi buffer 64KB 0x4000 ~ 0x7fff
	
  dpram_a14d32_nios   : dpram_a14d32
  port map(
    aclr        =>  not RSTn_I    ,  
    clock       =>  CLK_GI.main     ,  
	wren        =>  add_dpram_a14d32_wren , 
	wraddress   =>  add_dpram_wraddress , 
    data        =>  add_dpram_wr_data   ,  
	rden        =>  add_dpram_a14d32_rden ,
    rdaddress   =>  add_dpram_rdaddress  , 
    q           =>  add_dpram_rd_data  	
  );
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.rd_n = '0' and NIOSCPU_GI.addr_v(15) = '0' and NIOSCPU_GI.addr_v(14) = '1' then
      add_dpram_a14d32_rden <= '1' ;
    else
      add_dpram_a14d32_rden  <=  '0' ;
    end if;
  end process; 
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15) = '0' and NIOSCPU_GI.addr_v(14) = '1' then
      add_dpram_a14d32_wren <= '1' ;
    else
      add_dpram_a14d32_wren  <=  '0' ;
    end if;
  end process;   
  add_dpram_wraddress <= NIOSCPU_GI.addr_v(13 downto 0) ;
  add_dpram_rdaddress <= NIOSCPU_GI.addr_v(13 downto 0) ;

-- Multi buffer 128KB 0x8000 ~ 0xffff
	
  dpram_a15d32_nios   : dpram_a15d32
  port map(
    aclr        =>  not RSTn_I    ,  
    clock       =>  CLK_GI.main     ,  
	wren        =>  dpram_a15d32_wren , 
	wraddress   =>  dpram_wraddress , 
    data        =>  dpram_wr_data   ,  
	rden        =>  dpram_a15d32_rden ,
    rdaddress   =>  dpram_rdaddress  , 
    q           =>  dpram_rd_data  	
  );
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.rd_n = '0' and NIOSCPU_GI.addr_v(15) = '1' then
      dpram_a15d32_rden <= '1' ;
    else
      dpram_a15d32_rden  <=  '0' ;
    end if;
  end process;  
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15) = '1' then
      dpram_a15d32_wren <= '1' ;
    else
      dpram_a15d32_wren  <=  '0' ;
    end if;
  end process;    
  dpram_wraddress <= NIOSCPU_GI.addr_v(14 downto 0) ;
  dpram_rdaddress <= NIOSCPU_GI.addr_v(14 downto 0) ;

--imsi using----------------------------------------------------------------------------

  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.wr_n = '0' and NIOSCPU_GI.addr_v(15 downto 0) =  X"0400" then
		det_clr_reg_v <= '1' ;
    else
      det_clr_reg_v  <=  '0' ;
    end if;
  end process;    
  

-- rom
  rom_a12_d12_nios   : rom_a12_d12
  port map(
    address   	=>  rom_rdaddress  , 
    clock       =>  CLK_GI.main     ,  
	rden        =>  rom_rden ,
    q           =>  rom_rd_data  	
  );
  rom_rdaddress <= NIOSCPU_GI.addr_v(11 downto 0);	
  process(NIOSCPU_GI)  
  begin
    if NIOSCPU_GI.cs_n = '0' and NIOSCPU_GI.rd_n = '0' and NIOSCPU_GI.addr_v(15 downto 13) = "001" then -- 0x2000 ~
--      rom_rdaddress <= NIOSCPU_GI.addr_v(11 downto 0);	
	  rom_rden <= '1';
    else
--      ac_dpram_rd_add_v  <=  (others => '0') ;
	  rom_rden <= '0';
    end if;
  end process;
    
end behave ;


