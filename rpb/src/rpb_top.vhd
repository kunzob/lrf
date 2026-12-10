--  Top of RPB FPGA / 5CSXFC6C6U23I7N
library ieee ; 
use ieee.std_logic_1164.all ;
use ieee.std_logic_arith.all ;  
use ieee.std_logic_unsigned.all ;   
use work.pkg_rpb.all; 
        
entity rpb_top is                 
generic( 
  COMPILE_DATE  : std_logic_vector(31 downto 0) := X"20261210" ;   
  FPGA_VERSION  : std_logic_vector(11 downto 0) := X"001" ;  
  UNIT_ID_DEF   : std_logic_vector(7 downto 0) := X"01"   -- Unit Definition 1
); 
port(
  BD_RESETn_PI     : in  std_logic ;    ------------------------ AG23
  OSC_CLK_50M_PI     : in  std_logic ;    ------------------------ V11

--  UART_RX_PI  : in  std_logic ;    ------------------------ AG5 -- Nios1
--  UART_TX_PO  : out std_logic ;    ------------------------ AH4
--  UART2_RX_PI  : in  std_logic ;    ------------------------ AE4 -- Nios2
--  UART2_TX_PO  : out std_logic ;    ------------------------ AF4
  
--  SND_STOP_NE_ADC_MP572_PO     : out  std_logic ;  -------- AB26/AA26  -- adcmp572 11 + ,10 - diff output
  F_ADC_MP572_LE_PI     : in  std_logic ;  -------- Y17/Y18  
--  SND_STOP_NE_ADC_MP572_PO     : in  std_logic ;  -------- Y17/Y18
--  F_ADC_MP572_LE_PI     : out  std_logic ;  -------- AB26/AA26  -- adcmp572 11 + ,10 - diff output  
  RSV_SHT_TRG_PI  : in  std_logic ;  -------- Y24/W24

------------------------------------------------------------------------------------------------

  F_RS422_232_SHDNN    : out  std_logic ;   -- AG9 1
  F_RS422_232_SLEWN    : out  std_logic ;   -- AH9 1 
  F_RS422_232_TDTX_TERM    : out  std_logic ;   -- AE15 1
  F_RS422_232_TERM    : out  std_logic ;   -- AG10 1
  F_RS422_232_SEL    : out  std_logic ;   -- AF15  0
  F_RS422_232_FULLN    : out  std_logic ;   -- AH11 1

  F_RS422_232_TX_DE     : out  std_logic ;   -- AG8 232 tx
  F_RS422_232_RX2    : in  std_logic ;   -- AH8     232 rx

  F_RS422_232_TX      : out  std_logic ;   -- AF13 
  F_RS422_232_REN     : out  std_logic ;   -- AG13
  F_RS422_232_RX       : in  std_logic ;   -- U13
  F_TPS2115_STAT   : in  std_logic ;   -- AH12
--1.18  F_PWR_SAFE          : out  std_logic ;   -- AF17
  F_PWR_SAFE          : in  std_logic ;   -- AF17
  F_RS232_422_SEL    : in  std_logic ;   -- V13
  F_RESETN    : out  std_logic ;   -- AD19
  F_TXB_RS232_RxD    : out  std_logic ;   -- AE19
  F_TXB_RS232_TxD  : in  std_logic ;   -- AA18
  F_SHOT_TRG_IN   : out  std_logic ;   -- AA19
  F_LASING_LOCK  : out  std_logic ;   -- AG18
  F_READY        : in  std_logic ;   -- AH19
  F_ALARM        : in  std_logic ;   -- AD20
  F_TU_5V_EN  : out  std_logic ;   -- AE20
  F_RU_3_3V_EN  : out  std_logic ;   -- AG20
  F_RU_5V_EN  : out  std_logic ;   -- AF20
  F_RU_N5V_EN  : out  std_logic ;   -- AF21
  
  F_SWDIO  : inout  std_logic ;   -- AH22
  F_SWDCLK  : out  std_logic ;   -- AF23

  F_SW_SHUTDOWN  : out  std_logic ;   -- AG21
  
--  IMSI_TEST  : in  std_logic ;   -- W24

--  F_RS422_232_TX_DE  -- 19 RS422_232_TX tx / rs422 tx_n --AG8
--  F_RS422_232_TX     -- 17 RS422_TX_P   nc / rs422 tx_p --AF13
--  F_RS422_232_RX     -- 21 RS422_232_RX rx / rs422 rx_p -- U13
--  F_RS422_232_RX2    -- 23 RS422_232_P  nc / rs422 rx_n -- AH8
--  
--  2	RXD	RX+ f
--  3	TXD	TX-	h(Data-)
--  7	RTS	TX+	h(Data+)
--  8	CTS	RX-	f 

--  * fpga tx si335 22 F_RS422_232_TX -> 3 RS422_TX_P   => J1 17
--    fpga de si335 21 F_RS422_232_DE -> 4 RS232_422_TX => J1 19
--    de nomal high -> DIFFERENTIAL DRIVER / DIFFERENTIAL DRIVER Common mode by resister
--		     low  -> DRIVER OUTPUT SHORT CIRCUIT CURRENT
--  
--  si335 20 F_RS422_232_REN (F_AG13) active low for half fpga receive pin 7 
--  x J1  23 RS422_RX_N   => 6 si335 19   RS422_RX_N    F_RS422_232_RX  (F_U13)
--  x J1  21 RS232_422_RX => 7 si335 18   RS422_RX_P    F_RS422_232_RX2 (F_AH8)
--    J1  23 RS422_RX_N   => 19 si335 6   RS422_RX_N    F_RS422_232_RX  (F_U13)
--    J1  21 RS232_422_RX => 18 si335 7   RS422_RX_P    F_RS422_232_RX2 (F_AH8) * final receive 
--    J1  18 F_RS232_422_SEL => F_V13 * 0:422, 1:232

--  J3 9  F_TXB_RS232_RxD <= FPGA : out -- AE19
--  J3 11 F_TXB_RS232_TxD => FPGA : in  -- AA18

  
------------------------------------------------------------------------------------------------

  F_SPI_SCLK_PO         : out  std_logic ;    ------------------------ ---- AG28 A18
  F_SPI_SDO_PI        : in  std_logic ;    ------------------------ ---- AF28 B18
  F_SPI_SDI_PO        : out  std_logic ;    ------------------------ ---- AF25 C17
  
--del  F_S4_DAC_CS    : out  std_logic ;   -- AG15 -- DAC
  F_S5_BME_CS_PO       : out  std_logic ;    ------------------------ ---- AF27 J17 -- Temperature
  
  -- ad17 

------------------------------------------------------------------------------------------------
--bf dac  F_S6_IPM_ADC  : in  std_logic ;   -- AD17
--del  F_S6_DAC_RSTN  : out  std_logic ;   -- AD17
--del  F_S6_DAC_TRG  : out  std_logic ;   -- AH18
--new board not used  F_S1_P_DOWN   : out  std_logic ;   -- AG14
  
--del  F_S6_DAC_CLK  : out  std_logic ;   -- AB26/AA26
  
------------------------------------------------------------------------------------------------
  
  F_PMON_I2C0_SDAT : inout  std_logic ; ---------------------------- AH27
  F_PMON_I2C0_SCLK : out  std_logic ; ---------------------------- AG25
  
  
  
  
  
  DAC_DB   : out  std_logic_vector(13 downto 0) ; 
  -- Y8,Y4, W8, Y5, T8, AB4, U9, AA4, V10, AD4, AC4, U10, AA11, AE6
  
  F_AD9717_CLK   : out  std_logic; -- E8
  F_AD9717_SCLK   : out  std_logic; -- D8
  F_AD9717_SDIO   : inout  std_logic; -- E11
  F_S6_AD9717_RESET   : out  std_logic; -- Y11 
  -- low  in SPI mode. high to reset the SPI registers to their default values
  
  F_S6_AD9717_CS   : out  std_logic; -- D11
  -- In SPI mode, this pin serves as the active low chip select
  -- Power-Down (PWRDN). In pin mode, a logic high (pull-up to DVDDIO) powers down the device
     -- PWRDN (F_S6_AD9717_RESET) high -> Power Down mode 

  F_LT3482_SHDN   : out  std_logic; -- AG19
  F_S5_AD5683_CS   : out  std_logic; -- AC22  
  
------------------------------------------------------------------------------------------------
  ASW_SEL   : out  std_logic; -- AE9  
  
------------------------------------------------------------------------------------------------
  TEST_PT1    : out  std_logic;  -- AH5
  TEST_PT2    : out  std_logic;  -- AH6  
 
------------------------------------------------------------------------------------------------
  
  

  USER_LED_HPS   : out  std_logic_vector(3 downto 0) ; -- 2 d7 ac23 , 1 d6 ae24 , 3 d8 ah26 , 0 d5 ag26

  PCB_VER_PI   : in  std_logic_vector(2 downto 0) ; -- AG6, AF10, AF7
  TEST_SW_DBG    : in  std_logic_vector(3 downto 0) 
    
);
end rpb_top ;

architecture behave of rpb_top is
  
  signal bd_rstn            : std_logic ;
   
-------------------------------------------------------------------------
  signal HZ_BND_TYPE    : std_logic_vector(3 downto 0) ;
  signal BND_FRM        : std_logic_vector(15 downto 0) ;
  signal TEST_REQ       : std_logic;
  signal LSR_TRG_REQ     : std_logic;
  signal LSR_TRG_IN      : std_logic;
  signal TEST_STS       : std_logic_vector(63 downto 0) ;

-------------------------------------------------------------------------

  component Reset_n_clock is
  port(
    RSTn_I      : in  std_logic ;
    CLK_50M_I   : in  std_logic ;
    CLOCKS_O    : out  CLK_Form ;
    RSTn_O      : out  std_logic ;
    RSTn_long_O : out  std_logic 
  );
  end component ;

  component NIOSCPU_block is
  port(
    NIOSCPU_GO  : out  NIOSCPU_form ;
    CLK_GI      : in  CLK_form ;
    NIOSREG_GI  : in  NIOSREG_form ;
    TOPSIG_GI   : in  TOPSIG_form ;
    RSTn_I      : in  std_logic := '1'   -- 261209 FPGA logic reset (bd_rst_n)
  );
  end component ;

  component NIOSREG_block is
  port(
    RSTn_I      : in  std_logic ;
    CLK_GI      : in  CLK_form ;
    NIOSREG_GO  : out  NIOSREG_Form ;
    NIOSCPU_GI  : in  NIOSCPU_form ;
    I2CRES_GI   : in  I2CRES_form ;
    TOPSIG_GI   : in  TOPSIG_Form;	
	BND_TEST_GI : in  BND_TEST_Form ;
	TEST_SIG_GI : in  TEST_SIG_Form ;
    SPI_IF_GI   : in  SPI_IF_Form ;
    AD_SPI_IF_GI  : in  AD_SPI_IF_Form ;
    T_SPI_IF_GI   : in  T_SPI_IF_Form ;
	TEST_O      : out  std_logic_vector(3 downto 0) 	
  );
  end component ;

  component i2c_block is
  port(
    RSTn_I      : in  std_logic ;
    CLK_GI      : in  CLK_Form ;
    I2CRES_GO   : out  I2CRES_Form ;
    I2C_SCK_O   : out  std_logic ;
    I2C_SDA_IO  : inout  std_logic ;
    NIOSREG_GI  : in  NIOSREG_Form
  );
  end component ;

  signal clk_gr              : CLK_Form ;
  signal topsig_gr           : TOPSIG_Form ;
  signal nioscpu_gr          : NIOSCPU_form ;
  signal niosreg_gr          : NIOSREG_Form ;
  signal i2cres_gr           : I2CRES_Form ;
  signal bnd_test_gr         : BND_TEST_Form ;

  signal bd_rst_n        : std_logic ; 
  signal rst_long_n      : std_logic ; 

  signal i2c_block_rstn     : std_logic;
  signal bnd_test_block_rstn     : std_logic;
  signal spi_block_rstn     : std_logic;
  signal ad_spi_block_rstn     : std_logic;
  signal t_spi_block_rstn     : std_logic;

-------------------------------------------------------------------------

  component BND_TEST_block is
  port(
    RSTn_I                      : in  std_logic ;  
    CLK_GI                      : in  CLK_form ;
    NIOSREG_GI                  : in  NIOSREG_Form ;
    BND_TEST_GO                 : out  BND_TEST_Form ;
    SND_STOP_NE_ADC_MP572_O     : in  std_logic ;  
--    F_ADC_MP572_LE_I            : in  std_logic ;   
    RSV_SHT_TRG_I               : in  std_logic ;  
    F_SHOT_TRG                  : out  std_logic ;  
    TEST_O                      : out  std_logic_vector(3 downto 0)
  );
  end component ;      
  
  signal test_led   : std_logic_vector(3 downto 0) ;  
  signal test_clk   : std_logic_vector(3 downto 0) ;  
  
  component SPI_block is
  port(
	RSTn_I		: in	std_logic ;
	CLK_GI		: in	CLK_Form ;  

	SPI_IF_GO 	: out  SPI_IF_Form ;	
	TOPSIG_GI   : in   TOPSIG_Form ;
	BND_TEST_GI : in  BND_TEST_Form ;
	NIOSREG_GI	: in	NIOSREG_Form   
  );
  end component ;      

  component AD_SPI_block is
  port(
	RSTn_I		: in	std_logic ;
	CLK_GI		: in	CLK_Form ;  

	SPI_IF_GO 	: out  AD_SPI_IF_Form ;	
	NIOSREG_GI	: in	NIOSREG_Form   
  );
  end component ;      
  
  component T_SPI_block is
  port(
	RSTn_I		: in	std_logic ;
	CLK_GI		: in	CLK_Form ;  

	T_SPI_IF_GO 	: out  T_SPI_IF_Form ;	
	TOPSIG_GI   : in   TOPSIG_Form ;
	NIOSREG_GI	: in	NIOSREG_Form   
  );
  end component ;      
 
  signal spi_if_gr           : SPI_IF_Form ;
  signal ad_spi_if_gr           : AD_SPI_IF_Form ;
  signal t_spi_if_gr           : T_SPI_IF_Form ;
  signal rxm_io_cnt            : integer range 0 to 100000 ;  -- 261208 BME280 power-up hold counter
  signal rxm_io_ok             : std_logic ;                  -- 261208 '1' = RXM 3.3 V on for >= 2 ms
  signal f_ready_meta, f_ready_sync : std_logic ;             -- 261210 F_READY synchroniser
  signal ad_csn_sr             : std_logic_vector(2 downto 0) ; -- 261209 AD5683 SYNC history (50 MHz)
  signal ad_win                : std_logic ;                  -- 261209 '1' = AD5683 frame + 40-60 ns after SYNC rise
  signal pcb_ver_v       : std_logic_vector(2 downto 0) ;  
  
  signal board_info_v	: std_logic_vector(31 downto 0) ;  

  signal UART_RX_PI_nios        : std_logic ;
  signal UART2_RX_PI_nios       : std_logic ;
  signal UART_TX_PO_nios        : std_logic ;
  signal UART2_TX_PO_nios       : std_logic ;

--  signal SND_STOP_NE_ADC_MP572_PO_det    : std_logic ;
   
  component TEST_SIG_block is      
  port(
	RSTn_I      : in  std_logic ;  
	CLK_GI      : in  CLK_form ;
	NIOSREG_GI  : in  NIOSREG_Form ;
	BND_TEST_GI : in  BND_TEST_Form ;
	TEST_SIG_GO : out  TEST_SIG_Form ;
	TEST_O      : out  std_logic_vector(3 downto 0)      
  );
  end component ;         
   

  signal test_sig_gr         : TEST_SIG_Form ;
  signal add_rsv_sht_trg_i      : std_logic ;
  signal add_stop_ne_adc_mp572_lpbk_i     : std_logic ;
  signal txm_ready   : std_logic ;
  
--260427  signal txm_init_cnt : std_logic_vector(31 downto 0) ;  

-- 261210 boot speed-up: internal power-on reset (16 x 50 MHz clocks)
-- replaces BD_RESETn_PI (AG23)
  signal pwr_rst_n   : std_logic := '0';
  signal pwr_rst_cnt : integer range 0 to 15 := 0;
   
begin

  process(OSC_CLK_50M_PI)
  begin
    if rising_edge(OSC_CLK_50M_PI) then
      if pwr_rst_cnt = 15 then
        pwr_rst_n   <= '1';
      else
        pwr_rst_n   <= '0';
        pwr_rst_cnt <= pwr_rst_cnt + 1;
      end if;
    end if;
  end process;
  
  F_RESETN              <=  pwr_rst_n and niosreg_gr.txm_rst_reg_v; -- : out -- 261210 was BD_RESETn_PI
  F_LASING_LOCK         <=  niosreg_gr.l_lock_reg_v; -- F_READY ; -- : out 
		
  F_SWDIO               <= '1' when pwr_rst_n = '0' else '1' ; -- 261210 was BD_RESETn_PI
  F_SWDCLK              <= '1' ; -- imsi F_TPS2115_STAT and F_S1_P_DOWN and F_READY and F_ALARM ; --: out  
  F_SW_SHUTDOWN   <= niosreg_gr.sw_shutdown ; -- default '1' active '0' -- 0508 add
  
-- 261210 boot timing LEDs: D5 = FPGA logic reset released, D8 = Nios before UART init, D6 = Nios after UART init
  USER_LED_HPS(0) <= bd_rst_n; -- 261210 was '1'
  USER_LED_HPS(3) <= not niosreg_gr.nios_init_uart_bf; -- 261210 was '1'
  USER_LED_HPS(1) <= not niosreg_gr.nios_init_uart_af; -- 261210 was not F_ADC_MP572_LE_PI
  USER_LED_HPS(2) <= not niosreg_gr.rxm_nios_trg; -- not txm_ready; --niosreg_gr.test_slot_ing_reg_v; --'1' ; 

  txm_ready <= F_READY and niosreg_gr.pwr_txm_5v_v ;

-----------------------------------------------------------------------------------------------------

  Reset_n_clock_a : Reset_n_clock
  port map(
    RSTn_I      =>  pwr_rst_n      ,  --: in  std_logic ; -- 261210 was BD_RESETn_PI
    CLK_50M_I   =>  OSC_CLK_50M_PI ,  --: in  std_logic
    CLOCKS_O    =>  clk_gr         ,  --: out  CLK_Form ;
    RSTn_O      =>  bd_rst_n       ,  --: out  std_logic ;
    RSTn_long_O =>  rst_long_n        --: out  std_logic ; 
  );

  NIOSCPU_block_a : NIOSCPU_block
  port map(
    NIOSCPU_GO    =>  nioscpu_gr  ,  --: out  NIOSCPU_form ;
    CLK_GI        =>  clk_gr      ,  --: in  CLK_form ;
    NIOSREG_GI    =>  niosreg_gr  ,  --: in  NIOSREG_form ;
    TOPSIG_GI     =>  topsig_gr   ,  --: in  TOPSIG_form
    RSTn_I        =>  bd_rst_n       -- 261209 Nios starts only after the logic reset (261210: ~2 ms, was 1.5 s)
  );
  
  i2c_block_rstn <= bd_rst_n and niosreg_gr.pwr_fpga_save; 
  i2c_block_a : i2c_block
  port map(
    RSTn_I       =>  i2c_block_rstn and niosreg_gr.bp_rst_n     ,  --: in  std_logic ;
    CLK_GI       =>  clk_gr              ,  --: in  CLK_Form ;
    I2CRES_GO    =>  i2cres_gr           ,  --: out  I2CRES_Form ;
    I2C_SCK_O    =>  F_PMON_I2C0_SCLK    ,  --: out  std_logic_vector(3 downto 1) ;
    I2C_SDA_IO   =>  F_PMON_I2C0_SDAT    ,  --: inout  std_logic_vector(3 downto 1) ;
    NIOSREG_GI   =>  niosreg_gr             --: in  RTLREG_Form
  );

  topsig_gr.board_info_v    <= UNIT_ID_DEF & X"0" & FPGA_VERSION & X"0" & '0' & PCB_VER_PI ;
  
  topsig_gr.preset_n        <=  pwr_rst_n ; -- 261210 was BD_RESETn_PI
  topsig_gr.main_clk        <=  OSC_CLK_50M_PI ;  
  topsig_gr.com_date_v      <=  COMPILE_DATE ;

-- 261210 F_READY (AH19) from the TXM is asynchronous: 2-FF synchroniser on
-- the 50 MHz main clock, read by the Nios at NIOSREG 0x03E (bit 0). Read
-- only; it does not gate F_SHOT_TRG_IN (yet).
  process(bd_rst_n, clk_gr.main)
  begin
    if bd_rst_n = '0' then
      f_ready_meta <= '0' ;
      f_ready_sync <= '0' ;
    elsif rising_edge(clk_gr.main) then
      f_ready_meta <= F_READY ;
      f_ready_sync <= f_ready_meta ;
    end if;
  end process;
  topsig_gr.f_ready         <=  f_ready_sync ;
  
  topsig_gr.debug_rxd       <=  UART_RX_PI_nios ;
  topsig_gr.debug2_rxd       <=  UART2_RX_PI_nios ;
 
  topsig_gr.test_sw_dbg       <=  TEST_SW_DBG;
  
  UART_TX_PO_nios  <=  nioscpu_gr.debug_txd ;
  UART2_TX_PO_nios  <=  nioscpu_gr.debug2_txd ;
  
  NIOSREG_block_a : NIOSREG_block
  port map(
    RSTn_I        =>  bd_rst_n     ,  --: in  std_logic ;
    CLK_GI        =>  clk_gr       ,  --: in  CLK_form ;
    NIOSREG_GO    =>  niosreg_gr   ,  --: out  NIOSREG_Form ;
    NIOSCPU_GI    =>  nioscpu_gr   ,  --: in  NIOSCPU_form ;
    I2CRES_GI     =>  i2cres_gr    ,  --: in  I2CRES_form ;
	BND_TEST_GI   =>  bnd_test_gr  ,	
	TEST_SIG_GI	  =>  test_sig_gr ,	
    SPI_IF_GI     =>  spi_if_gr    ,	
    AD_SPI_IF_GI     =>  ad_spi_if_gr    ,	
    T_SPI_IF_GI   =>  t_spi_if_gr    ,
    TOPSIG_GI     =>  topsig_gr    ,    --: in  TOPSIG_Form
	TEST_O        =>  open
  );

    bnd_test_block_rstn <= bd_rst_n and niosreg_gr.pwr_fpga_save; 
    BND_TEST_block_a : BND_TEST_block
    port map(
      RSTn_I        =>  bnd_test_block_rstn and niosreg_gr.bp_rst_n ,  --: in  std_logic ;
      CLK_GI        =>  clk_gr              ,  --: in  CLK_form ;
      NIOSREG_GI    =>  niosreg_gr          ,  --: in  NIOSREG_Form ;	  
      BND_TEST_GO   =>  bnd_test_gr         ,
      SND_STOP_NE_ADC_MP572_O     => add_stop_ne_adc_mp572_lpbk_i , -- snd_stop_ne_adc_mp572_det
      RSV_SHT_TRG_I               => add_rsv_sht_trg_i, --
	  F_SHOT_TRG                  => open,        -- laser triger request out
  	  TEST_O                      => open
    );
  add_stop_ne_adc_mp572_lpbk_i <= bnd_test_gr.test_sig_out when niosreg_gr.test_slot_ing_reg_v = '1'  else F_ADC_MP572_LE_PI;
  add_rsv_sht_trg_i <= test_sig_gr.rsv_sht_tgr_i  when niosreg_gr.test_slot_ing_reg_v = '1'  else RSV_SHT_TRG_PI;

  F_SHOT_TRG_IN <= bnd_test_gr.f_shot_trg_req; 
  
  spi_block_rstn <= bd_rst_n and niosreg_gr.pwr_fpga_save; 
  ad_spi_block_rstn <= bd_rst_n and niosreg_gr.pwr_fpga_save; 
  t_spi_block_rstn <= bd_rst_n and niosreg_gr.pwr_fpga_save; 
  
-- 261208 BME280 datasheet 3.2: no interface pin high while VDDIO is off.
-- Hold BME_CS, SCLK and MOSI low until RXM 3.3 V has been enabled for 2 ms
-- (rail ramp ~0.5 ms + BME280 start-up 2 ms). Firmware waits >= 2.5 ms after
-- enabling the rail before the first SPI transfer.
  process(bd_rst_n, clk_gr.main)
  begin
    if bd_rst_n = '0' then
      rxm_io_cnt <= 0 ;
      rxm_io_ok  <= '0' ;
    elsif rising_edge(clk_gr.main) then  -- 50 MHz
      if niosreg_gr.pwr_ru_3_3v_v = '0' then
        rxm_io_cnt <= 0 ;
        rxm_io_ok  <= '0' ;
      elsif rxm_io_cnt = 100000 then     -- 2 ms
        rxm_io_ok  <= '1' ;
      else
        rxm_io_cnt <= rxm_io_cnt + 1 ;
      end if;
    end if;
  end process;

  F_S5_BME_CS_PO <= t_spi_if_gr.spi_if_csn_ab and rxm_io_ok ;  -- 261208 low while RXM off / settling
  t_spi_block_a : t_spi_block
  port map(
    RSTn_I       =>  t_spi_block_rstn and niosreg_gr.bp_rst_n ,  --: in  std_logic ;
    CLK_GI       =>  clk_gr           ,  --: in  CLK_Form ;
    T_SPI_IF_GO    =>  t_spi_if_gr    ,  --: out  std_logic_vector(3 downto 1) ;
    TOPSIG_GI    =>  topsig_gr        ,  --: in  TOPSIG_Form
    NIOSREG_GI   =>  niosreg_gr          --: in  RTLREG_Form
  );
  

--  F_SPI_SCLK_PO  <= spi_if_gr.spi_if_clk when spi_if_gr.spi_if_csn = '0' else 
--					t_spi_if_gr.spi_if_clk when t_spi_if_gr.spi_if_csn = '0' else
--                    '1' ;  
-- 261209 APD bias DAC (AD5683, VLOGIC on +3V3_F) must be writable while the
-- RXM 3.3 V is off (25 C code at boot, before TXM/RXM on). An AD5683 frame
-- (SYNC low, ~1 us) always gets the bus. Outside an AD5683 frame the 261208
-- rule stays: SCLK/MOSI low while RXM 3.3 V is off or settling.
-- While RXM is off SCLK idles low. ad_win keeps the AD5683 clock selected
-- for 40-60 ns after SYNC rises (that clock is '1' once SYNC is high), so SCLK
-- only drops after AD5683 t11 (SYNC rise to SCLK fall >= 10 ns) and that edge
-- is never counted as a 25th clock. ad_win has one input held at '1' across
-- the SYNC rise, so the mux select does not change there (no hazard).
  process(bd_rst_n, clk_gr.main)
  begin
    if bd_rst_n = '0' then
      ad_csn_sr <= (others => '1') ;
    elsif rising_edge(clk_gr.main) then  -- 50 MHz
      ad_csn_sr <= ad_csn_sr(1 downto 0) & ad_spi_if_gr.spi_if_csn ;
    end if;
  end process;
  ad_win <= '1' when ad_spi_if_gr.spi_if_csn = '0' or ad_csn_sr /= "111" else '0' ;

  F_SPI_SCLK_PO  <= ad_spi_if_gr.spi_if_clk when ad_win = '1' else  -- 261209 AD5683 frame first
                    '0' when rxm_io_ok = '0' else  -- 261208 low while RXM off / settling (BME280 3.2)
					t_spi_if_gr.spi_if_clk when t_spi_if_gr.spi_if_csn = '0' else
                    '1' ;
--  F_SPI_SCLK_PO  <= t_spi_if_gr.spi_if_clk when t_spi_if_gr.spi_if_csn = '0' else '1' ;  


					
--  F_SPI_SDI_PO  <=  spi_if_gr.spi_if_mosi when spi_if_gr.spi_if_csn = '0' else
--					t_spi_if_gr.spi_if_mosi when t_spi_if_gr.spi_if_csn = '0' else  
--                    '1' ;  
  F_SPI_SDI_PO  <=  ad_spi_if_gr.spi_if_mosi when ad_win = '1' else  -- 261209 AD5683 frame first
                    '0' when rxm_io_ok = '0' else  -- 261208 low while RXM off / settling (BME280 3.2)
					t_spi_if_gr.spi_if_mosi when t_spi_if_gr.spi_if_csn = '0' else  
                    '1' ;
--   F_SPI_SDI_PO  <=  t_spi_if_gr.spi_if_mosi when t_spi_if_gr.spi_if_csn = '0' else '1' ;   
                     
  
--  topsig_gr.ipm_adc <= F_S6_IPM_ADC;
--0508  F_S6_DAC_RSTN <= niosreg_gr.rxm_dac_rstn ;
--del  F_S6_DAC_RSTN <= niosreg_gr.rxm_dac_rstn and BD_RESETn_PI and niosreg_gr.pwr_ru_3_3v_v;
--  F_S6_DAC_TRG <= niosreg_gr.rxm_nios_trg and BD_RESETn_PI and niosreg_gr.pwr_ru_3_3v_v; --imsi bnd_test_gr.rxm_dac_trg;
--  F_S6_DAC_TRG <= niosreg_gr.rxm_nios_trg and bnd_test_gr.rxm_dac_trg; --and BD_RESETn_PI and niosreg_gr.pwr_ru_3_3v_v; --imsi ;
--del  F_S6_DAC_TRG <= niosreg_gr.rxm_nios_trg and not(RSV_SHT_TRG_PI) ;
  
--0512  F_S6_DAC_CLK <= '0' when niosreg_gr.pwr_ru_3_3v_v = '0' else OSC_CLK_50M_PI;
--del  process(niosreg_gr.pwr_ru_3_3v_v, niosreg_gr.rxm_clk_sel)  
--del  begin
--del    if niosreg_gr.pwr_ru_3_3v_v = '0' then 
--del		F_S6_DAC_CLK <= '0';
--del    else
--del		if niosreg_gr.rxm_clk_sel = "11" then
--del			F_S6_DAC_CLK <= bnd_test_gr.pll_150m_clk;			
--del		elsif niosreg_gr.rxm_clk_sel = "10" then
--del			F_S6_DAC_CLK <= bnd_test_gr.pll_75m_clk;
--del		elsif niosreg_gr.rxm_clk_sel = "01" then
--del			F_S6_DAC_CLK <= bnd_test_gr.pll_37_5m_p0_clk;
--del		else 
--del			F_S6_DAC_CLK <= bnd_test_gr.pll_18_75m_clk;
--del		end if;
--del    end if;
--del  end process;
  
--0514  F_S1_P_DOWN <= niosreg_gr.pdown_reg_v;


--TXM UART 115200-------------------------------------------------------------------------- 
  -- UART2_TX,UART2_RX for console   -- "00"  -- Nios_FPGA UART2_TX_nios,UART_RX_nios
      -- "11"                         -- "01" or "10"
  -- J3 F_TXB_RS232_RxD (out), F_TXB_RS232_TxD (in)
--------------------------------------------------------------------------------------------	

--  F_RS422_232_TX_DE  -- 19 RS422_232_TX tx / rs422 tx_n --AG8
--  F_RS422_232_TX     -- 17 RS422_TX_P   nc / rs422 tx_p --AF13
--  F_RS422_232_RX     -- 21 RS422_232_RX rx / rs422 rx_p -- U13
--  F_RS422_232_RX2    -- 23 RS422_232_P  nc / rs422 rx_n -- AH8
			  
--  si335 20 F_RS422_232_REn (F_AG13) active low for half fpga receive pin 7 
--    J1  18 F_RS232_422_SEL => F_V13 * 0:422, 1:232
--  x J1  23 RS422_RX_N   => 6 si335 19   RS422_RX_N    F_RS422_232_RX  (F_U13)
--  x J1  21 RS232_422_RX => 7 si335 18   RS422_RX_P    F_RS422_232_RX2 (F_AH8)
--    J1  23 RS422_RX_N   => 19 si335 6   RS422_RX_N    F_RS422_232_RX  (F_U13)
--    J1  21 RS232_422_RX => 18 si335 7   RS422_RX_P    F_RS422_232_RX2 (F_AH8) * final receive 
 
-- power save

-- txm
  F_TU_5V_EN            <=  pwr_rst_n and niosreg_gr.pwr_txm_5v_v; -- : out 
-- ru  
  F_RU_5V_EN            <=  pwr_rst_n and niosreg_gr.pwr_ru_5v_v; -- : out 
  F_RU_3_3V_EN          <=  pwr_rst_n and niosreg_gr.pwr_ru_3_3v_v; -- : out 
  F_RU_N5V_EN      	 	<=  pwr_rst_n and niosreg_gr.pwr_ru_3_3v_v; -- : out 
  
--260427	process(BD_RESETn_PI, bnd_test_gr.pll_150m_clk, niosreg_gr.det_clr_reg_v) 
--260427	begin
--260427		if BD_RESETn_PI = '0' or niosreg_gr.det_clr_reg_v = '1' then
--260427			txm_init_cnt <= (others => '0') ;
--260427		elsif bnd_test_gr.pll_150m_clk'event and bnd_test_gr.pll_150m_clk = '1' then
--260427			if niosreg_gr.pwr_txm_5v_v = '1' and txm_ready = '0' then
--260427				txm_init_cnt <= txm_init_cnt + '1' ;
--260427			end if ; 
--260427		end if;
--260427	end process;	
--260427	topsig_gr.txm_init_cnt <= txm_init_cnt;

-- test signal
    TEST_SIG_block_a : TEST_SIG_block
    port map(
      RSTn_I        =>  bnd_test_block_rstn and niosreg_gr.bp_rst_n ,  --: in  std_logic ;
      CLK_GI        =>  clk_gr              ,  --: in  CLK_form ;
      NIOSREG_GI    =>  niosreg_gr          ,  --: in  NIOSREG_Form ;	  
      BND_TEST_GI   =>  bnd_test_gr         ,
      TEST_SIG_GO   =>  test_sig_gr         ,	  
  	  TEST_O        => open 
    );

  F_RS422_232_SHDNN     <= niosreg_gr.RS422_232_SHDNN; -- : out 
  F_RS422_232_SLEWN     <= niosreg_gr.RS422_232_SLEWN; -- : out 
  F_RS422_232_TDTX_TERM <= niosreg_gr.RS422_232_TDTX_TERM; -- : out 
  F_RS422_232_TERM      <= niosreg_gr.RS422_232_TERM; -- F_RS422_232_TERM : 
  F_RS422_232_SEL <= not F_RS232_422_SEL; --'0' ; -- F_RS422_232_SEL '0' rs232 / -- F_RS232_422_SEL : in gnd 422, floating 232
  F_RS422_232_FULLN     <= niosreg_gr.RS422_232_FULLN; -- : out 
  F_RS422_232_REN <= '0' ; -- receive enable when low

--------------------------------------------------------------------------------------------	
 --new version --CPU UART 57600-----------------------------------------------------------------------------------------------------
--new version -- TEST_SW_DBG(1) : Host UART CON <-> Nios 1 default , '0' 
--new version -- TEST_SW_DBG(2) : TXM <-> Nios 2 default , '0' TXM <-> Host UART CON
--new version 		  
   F_RS422_232_TX <= '1' when F_RS232_422_SEL = '1' else UART_TX_PO_nios;
   F_RS422_232_TX_DE <= '1' when F_RS232_422_SEL = '0' else
                       UART_TX_PO_nios when TEST_SW_DBG(2) = '1' and TEST_SW_DBG(1) = '1' else  
 					   F_TXB_RS232_TxD when TEST_SW_DBG(2) = '0' else '1' ;
 					   
   UART_RX_PI_nios <= F_RS422_232_RX2 when F_RS232_422_SEL = '0' else
                      F_RS422_232_RX2 when TEST_SW_DBG(1) = '1' else '1' ;    
                      						  
   UART2_RX_PI_nios <= F_TXB_RS232_TxD when TEST_SW_DBG(2) = '1' else '1'  ;
                       
   F_TXB_RS232_RxD <= UART2_TX_PO_nios when TEST_SW_DBG(2) = '1' else F_RS422_232_RX2; 
					 

--------------------------------------------------------------------------------------------	
  -- UART2 115,200 tx connector
  -- Nios uart2 rx				    
				  
  -- TXM RX			  

---- org src
--  F_RS422_232_TX_DE <= UART_TX_PO_nios when TEST_SW_DBG(1 downto 0) = "01" or TEST_SW_DBG(1 downto 0) = "10" else 
--						UART_RX_PI; 						
--  UART_RX_PI_nios <= UART_RX_PI when TEST_SW_DBG(1 downto 0) = "00" or TEST_SW_DBG(1 downto 0) = "11" else    
--                     F_RS422_232_RX2 ; 
--  UART_TX_PO <= UART_TX_PO_nios when TEST_SW_DBG(1 downto 0) = "00" or TEST_SW_DBG(1 downto 0) = "11" else         
--                F_RS422_232_RX2 ;   -- Nios uart rx				    
--
-----
--  UART2_TX_PO <= UART2_TX_PO_nios when TEST_SW_DBG(3 downto 2) = "00" else        
--                 F_TXB_RS232_TxD when TEST_SW_DBG(3 downto 2) = "11" else                  
--				  '1';
--  -- Nios uart2 rx				    
--  UART2_RX_PI_nios <= UART2_RX_PI when TEST_SW_DBG(3 downto 2) = "00" else   
--                  F_TXB_RS232_TxD when TEST_SW_DBG(3 downto 2) = "01" or TEST_SW_DBG(3 downto 2) = "10" else
--				  '1';
--				  
--  -- TXM RX			  
--  F_TXB_RS232_RxD <= UART2_RX_PI when TEST_SW_DBG(3 downto 2) = "11" else  
--                UART2_TX_PO_nios when TEST_SW_DBG(3 downto 2) = "01" or TEST_SW_DBG(3 downto 2) = "10" else  
--                '1' ;  -- "00" UART1 NIOS from connector

-----------------------------------------------------
  DAC_DB <= bnd_test_gr.dac_db; --  : out  std_logic_vector(13 downto 0) ; 
  F_AD9717_CLK  <= bnd_test_gr.dac_dclkio; --  : out  std_logic; -- E8
  
  F_S6_AD9717_RESET   <= not(spi_block_rstn and niosreg_gr.bp_rst_n) ; -- '0'; --  : out  std_logic; -- Y11
  
  F_S6_AD9717_CS <= spi_if_gr.spi_if_csn ;   
  
--del  topsig_gr.spi_miso <= F_SPI_SDO_PI;  
  topsig_gr.t_spi_miso <= F_SPI_SDO_PI;
  topsig_gr.spi_miso <= F_AD9717_SDIO;  
  F_AD9717_SDIO <= spi_if_gr.spi_if_mosi when spi_if_gr.spi_if_csn = '0' and spi_if_gr.spi_if_rd_time = '0' else 'Z' ;
  F_AD9717_SCLK <= spi_if_gr.spi_if_clk when spi_if_gr.spi_if_csn = '0' else '1' ;  
  
  spi_block_a : spi_block
  port map(
    RSTn_I       =>  spi_block_rstn and niosreg_gr.bp_rst_n ,  --: in  std_logic ;
    CLK_GI       =>  clk_gr         ,  --: in  CLK_Form ;
    SPI_IF_GO    =>  spi_if_gr      ,  --: out  std_logic_vector(3 downto 1) ;
    TOPSIG_GI    =>  topsig_gr      ,  --: in  TOPSIG_Form
	BND_TEST_GI  =>  bnd_test_gr    ,
    NIOSREG_GI   =>  niosreg_gr        --: in  RTLREG_Form
  );
-----------------------------------------------------

  F_LT3482_SHDN    <= spi_block_rstn and niosreg_gr.bp_rst_n ; -- AG19
-----------------------------------------------------
  F_S5_AD5683_CS    <= ad_spi_if_gr.spi_if_csn; -- AC22  
  ad_spi_block_a : ad_spi_block
  port map(
    RSTn_I       =>  ad_spi_block_rstn and niosreg_gr.bp_rst_n ,  --: in  std_logic ;
    CLK_GI       =>  clk_gr         ,  --: in  CLK_Form ;
    SPI_IF_GO    =>  ad_spi_if_gr      ,  --: out  std_logic_vector(3 downto 1) ;
    NIOSREG_GI   =>  niosreg_gr        --: in  RTLREG_Form
  );
  
-----------------------------------------------------
  ASW_SEL <= '0';
-----------------------------------------------------

  TEST_PT1  <= bnd_test_gr.pll_37_5m_p0_clk;
  TEST_PT2  <= bnd_test_gr.pll_37_5m_p90_clk;

-- clk  
--  TEST_PT2  <= ad_spi_if_gr.spi_if_clk when ad_spi_if_gr.spi_if_csn = '0' else 
--					t_spi_if_gr.spi_if_clk when t_spi_if_gr.spi_if_csn = '0' else
--                    '1' ;  
    
-- sdo					
--  TEST_PT2 <= ad_spi_if_gr.spi_if_mosi when ad_spi_if_gr.spi_if_csn = '0' else
--					t_spi_if_gr.spi_if_mosi when t_spi_if_gr.spi_if_csn = '0' else  
--                    '1' ;  
			
end behave ;
