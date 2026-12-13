-->	Package...
library	ieee;
use	ieee.std_logic_1164.all;

package pkg_rpb is
 type diag_words_t is array(0 to 75) of std_logic_vector(31 downto 0);
	
	type CLK_Form is
	record
		Main		: std_logic ;
		Half		: std_logic ;
		Pulse		: std_logic ;
		Usec		: std_logic ;
		Msec		: std_logic ;
		clk_ser		: std_logic ;
		i2c_clk		: std_logic ;
	end record;

	type TOPSIG_Form is
	record
		preset_n	    : std_logic ;
		main_clk	    : std_logic ;
		com_date_v		: std_logic_vector(31 downto 0) ;
		debug_rxd		: std_logic ;
		debug2_rxd		: std_logic ;
		spi_miso		: std_logic ;
		t_spi_miso		: std_logic ;
		test_sw_dbg     : std_logic_vector(3 downto 0) ;
		board_info_v	: std_logic_vector(31 downto 0) ;
		ipm_adc 		: std_logic ;
		f_ready 		: std_logic ;  -- 261210 TXM F_READY (AH19), 2-FF synchronised
--260427		txm_init_cnt	: std_logic_vector(31 downto 0) ;
	end record;

	type NIOSCPU_Form is
	record
		addr_v			: std_logic_vector(15 downto 0) ;
		cs_n			: std_logic ;
		rd_n			: std_logic ;
		wr_n			: std_logic ;
		wr_data_v		: std_logic_vector(31 downto 0) ;
		debug_txd		: std_logic ;
		debug2_txd		: std_logic ;
	end record;


	type NIOSREG_Form is
	record
 diag_control : std_logic_vector(1 downto 0);
 completion_legacy_mode : std_logic;
		bp_rst_n			: std_logic ;
		bp_fail				: std_logic ;
		i2c_csn				: std_logic ;
		i2c_rw_sel			: std_logic_vector(7 downto 0);	
		i2c_wrdata_v		: std_logic_vector(15 downto 0);					
		i2c_wrdata_v2		: std_logic_vector(7 downto 0);	
		rd_data_v			: std_logic_vector(31 downto 0);
        init_done_v		    : std_logic_vector(7 downto 0);	
--260427        bnd_type	        : std_logic_vector(3 downto 0);	
		bnd_add_v           : std_logic_vector(3 downto 0);	
		dpram_rd_hadd_v     : std_logic_vector(7 downto 0);	-- bnd add 4bit, pulse add 256 (150)
		dpram_rd_ladd_v     : std_logic_vector(8 downto 0);	
		dpram_rd_en         : std_logic;
		pls_add_v           : std_logic_vector(7 downto 0);	
		nios_bnd_test_st    : std_logic;
		hz_type_reg_v      : std_logic_vector(7 downto 0);	
		txm_continus_v     : std_logic;
		test_start_reg_v    : std_logic;
		clr_start_reg_v     : std_logic;
		pwr_save_reg_v      : std_logic_vector(31 downto 0);		
		spi_if_reg_v		: std_logic_vector(31 downto 0);	
		t_spi_if_reg_v		: std_logic_vector(31 downto 0);		
		ad_spi_if_reg_v		: std_logic_vector(31 downto 0);	
		spi_start_reg_v     : std_logic;
		tspi_start_reg_v     : std_logic;
		ad_spi_start_reg_v     : std_logic;
		
		ac_dpram_rd_add_v	: std_logic_vector(12 downto 0);
		ac_dpram_rd_en      : std_logic;	

--		ac_dpram_2p_add_v	: std_logic_vector(12 downto 0);
--		ac_dpram_2p_rd_en      : std_logic;	
--		ac_dpram_2p_wr_en      : std_logic;	
--		ac_dpram_2p_data_v	: std_logic_vector(31 downto 0);
		
		test_slot_ing_reg_v		: std_logic;		
		test_slot_reg_v		: std_logic_vector(15 downto 0);
--		test_phase_reg_v    : std_logic_vector(1 downto 0);
		pwr_txm_5v_v   		: std_logic;		
		pwr_ru_5v_v   		: std_logic;		
		pwr_ru_3_3v_v   	: std_logic;		
		pwr_fpga_save   	: std_logic;	
		
--		iadc_reg_v      	: std_logic;	
		pdown_reg_v     	: std_logic;	
		txm_rst_reg_v   	: std_logic;	
		l_lock_reg_v    	: std_logic;		
		det_clr_reg_v    	: std_logic;
--260427		txm_init_time_test_v : std_logic_vector(3 downto 0);
		txm_stop_v			: std_logic; 
		lpbk_sqc_reg_v	: std_logic_vector(31 downto 0) ;
		pls_80ms_test_done 	: std_logic; 
		pls_80ms_test_mask 	: std_logic; 	
		rxm_rampping_mask 	: std_logic; 	
		rxm_dac_rstn 	: std_logic; 	
		sw_shutdown 	: std_logic; 	
		rxm_clk_sel 	: std_logic_vector(1 downto 0);
		rxm_nios_trg	: std_logic; 	
		
		RS422_232_SHDNN : std_logic;
		RS422_232_SLEWN : std_logic;
		RS422_232_TDTX_TERM : std_logic;
		RS422_232_TERM : std_logic;
		RS422_232_FULLN : std_logic;
		dac_iq_sel	: std_logic ; -- imsi
		dac_iq_data	: std_logic_vector(31 downto 0) ; -- imsi
		nios_init_uart_bf	: std_logic ; -- 261210 boot timing LED
		nios_init_uart_af	: std_logic ; -- 261210 boot timing LED
		
	end record;

	type I2CRES_Form is
	record
		busy			: std_logic ;
		fail			: std_logic ;
		rd_data_v		: std_logic_vector(7 downto 0) ;
	end record;

	type BND_TEST_Form is
	record
 diag_words : diag_words_t;
		dpram_rd_data_v		    : std_logic_vector(31 downto 0) ;
		ac_dpram_rd_data_v      : std_logic_vector(31 downto 0) ;
		ac_dpram_2p_rd_data_v      : std_logic_vector(31 downto 0) ;
		test_status    			: std_logic_vector(31 downto 0) ;
		lsr_trg_point           : std_logic_vector(3 downto 0) ;
		hz_cnt       			: std_logic_vector(3 downto 0) ;
		bnd_type    	: std_logic_vector(3 downto 0) ;  -- a, 5, 1 -- 3 kinds -- how many of 150 pulse 
		again_hz_type	: std_logic_vector(3 downto 0) ;  -- a, 5, 3, 1 -- 3 kinds -- how many of send bundle(pulse groups) 
		cnt_sng_type	: std_logic ; -- cnt_sig_type; '1' continuous '0' single

		rsv_sht_trg_in_det	    : std_logic ;
		snd_stop_ne_adc_mp572_det	    : std_logic ;
		f_shot_trg_req 	        : std_logic ;
		pls_test_st 	: std_logic ;
		rst_p0_n        : std_logic ; -- 261214 reset released on P0
		test_start_p0   : std_logic ; -- 261214 test_start_reg_v synchronized to P0
		pll_150m_clk         : std_logic ;
		pll_150m_locked       : std_logic ;
		pll_75m_clk	: std_logic ; 
		pll_37_5m_p0_clk	: std_logic ; 
		pll_37_5m_p90_clk	: std_logic ; 
		pll_37_5m_p180_clk	: std_logic ; 
		pll_37_5m_p270_clk	: std_logic ; 
		test_sig_out	: std_logic ;
		pls_5ms_test_time : std_logic ;
		pls_80ms_test_time : std_logic ;
--		spi_if_reg_v		: std_logic_vector(31 downto 0);	
--		spi_start_reg_v     : std_logic;
--		spi_using_cnt_v     : std_logic;	
		rxm_dac_trg 	: std_logic; 
		pll_18_75m_clk 	: std_logic; 
		dac_db 	: std_logic_vector(13 downto 0);
		dac_dclkio	: std_logic; 
		total_test_end : std_logic;
	end record;

	type SPI_IF_Form is
	record
		spi_if_ing		        : std_logic ;
		spi_if_csn		        : std_logic ;
		spi_if_rd_time		    : std_logic ; -- ad9106 add
		spi_if_clk		        : std_logic ;
		spi_if_mosi		        : std_logic ;
		spi_if_bk_reg_v		  	: std_logic_vector(31 downto 0) ;
		spi_read_cmd	        : std_logic ;
	end record;

	type AD_SPI_IF_Form is
	record
		spi_if_ing		        : std_logic ;
		spi_if_csn		        : std_logic ;
		spi_if_clk		        : std_logic ;
		spi_if_mosi		        : std_logic ;
	end record;
	
	type T_SPI_IF_Form is
	record
		spi_if_ing		        : std_logic ;
		spi_if_csn		        : std_logic ;
		spi_if_csn_ab	        : std_logic ;
		spi_if_clk		        : std_logic ;
		spi_if_mosi		        : std_logic ;
		spi_if_bk_reg_v		  	: std_logic_vector(31 downto 0) ;
		spi_read_cmd	        : std_logic ;
	end record;
	
	type TEST_SIG_Form is
	record
		rsv_sht_tgr_i	    : std_logic ;		
		test_lpbk_sig	 : std_logic ;

		dpram_rd_data_v		    : std_logic_vector(31 downto 0) ;
		ac_dpram_rd_data_v      : std_logic_vector(31 downto 0) ;
		test_status    			: std_logic_vector(31 downto 0) ;
		lsr_trg_point           : std_logic_vector(3 downto 0) ;
		intv_100ms_cnt           : std_logic_vector(31 downto 0) ;
		hz_cnt       			: std_logic_vector(3 downto 0) ;
	end record;
	
end pkg_rpb;

