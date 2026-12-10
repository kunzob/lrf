#include "main.h"

static int prepare_single_shot(void);
static void las_rails_on(void);
static int las_txm_start(void);
static void rails_on(void);
extern alt_32 usec_timer_snap(void);
static void bit_command(unsigned int which);
static void pulse_delay(void);
static void lrf_host_command(void);
static int accumulate(void);
static unsigned int las_rdy_seen;  /* 261210: F_READY seen high during accumulation */
static unsigned int f_ready(void) { return bp_read(F_READY_CS) & 1u; }
static int parse_hex_word(const unsigned char *text, unsigned int max_digits, unsigned int *value);
void clear_U0struct(void)
{
	memset(&debug_st, 0x00, sizeof(debug_st));
}

void rsPutcPort0(alt_u8 ch)
{
	unsigned int status;

	status = IORD_ALTERA_AVALON_UART_STATUS(UART_0_BASE);
	while(1)
	{
		if ((status & ALTERA_AVALON_UART_STATUS_TRDY_MSK) && (status & ALTERA_AVALON_UART_STATUS_TMT_MSK))
		{
			IOWR_ALTERA_AVALON_UART_TXDATA(UART_0_BASE, ch);
			waiting(500);
			break;
		}
	}
}

void rsPutnPort0(alt_u8 *s)
{
	while (*s)
	{
		rsPutcPort0(*s++);
	}
}

void clear_U1struct(void)
{
	memset(&uart1_st, 0x00, sizeof(uart1_st));
}

void rsPutcPort1(alt_u8 ch)
{
	unsigned int status;

	status = IORD_ALTERA_AVALON_UART_STATUS(UART_1_BASE);
	while(1)
	{
		if ((status & ALTERA_AVALON_UART_STATUS_TRDY_MSK) && (status & ALTERA_AVALON_UART_STATUS_TMT_MSK))
		{
			IOWR_ALTERA_AVALON_UART_TXDATA(UART_1_BASE, ch);

			waiting(500);
			break;
		}
	}
}

void rsPutnPort1(alt_u8 *s)
{
	while (*s)
	{
		rsPutcPort1(*s++);
	}
}

void displayPROMPT(void)
{
	rsPutnPort0("\n\r-> ");
}

/* ---------------------------------------------------------------------
 *  Operating modes (LRF 6019 manual 6.1 / 5.8)
 *
 *  SBM  Normal  -> Standby : TXM/RXM off, FPGA measurement logic in reset
 *                            (PWR_SAVE_CS = 0x0000). Nios + UART keep running.
 *  NOM  Standby -> Normal  : logic released (PWR_SAVE_CS = 0x0001);
 *                            TXM/RXM stay off until the next measurement.
 *  OFM  Normal  -> Off     : F_SW_SHUTDOWN = 0, the STM32L011 cuts the FPGA
 *                            power. Refused in Standby (manual: Standby -> Off
 *                            only by a PWR_SAFE rising edge).
 *  NOM in Normal            : reply only, no change.
 *
 *  In Standby only FLAS and NOM run; every other command (OFM and SBM
 *  included) gets "STANDBY: CMD BLOCKED".
 *  After OFM every command is ignored until the power is removed.
 *  Power-up and wake-up from Off always start in Normal.
 * ------------------------------------------------------------------- */
#define OPM_NORMAL   0u
#define OPM_STANDBY  1u
#define OPM_OFF      2u     /* shutdown requested, waiting for power loss */

static unsigned int opm = OPM_NORMAL;

/* Commands that may run in Standby. */
static const char *const standby_allowed[] = { "FLAS", "NOM" };

/* Returns 1 when the command may run in the current mode. */
static int opmode_gate(unsigned char *cmd)
{
    unsigned int i;

    if (opm == OPM_OFF) return 0;                /* ignore everything */
    if (opm != OPM_STANDBY) return 1;
    for (i = 0u; i < sizeof(standby_allowed) / sizeof(standby_allowed[0]); ++i)
        if (str_cmp(cmd, (unsigned char *)standby_allowed[i]) == 0) return 1;
    rsPutnPort0((alt_u8 *)"\n\rSTANDBY: CMD BLOCKED\n");
    return 0;
}

/* Mode changes without output; shared by the console (SBM/NOM/OFM) and
 * the LRF protocol (>LM,Op,x). */
static void opm_set_standby(void)
{
    if (opm != OPM_STANDBY) {
        bp_write(PWR_SAVE_CS, 0x0u);       /* rails off + pwr_fpga_save = 0 */
        opm = OPM_STANDBY;
    }
}

static void opm_set_normal(void)
{
    if (opm == OPM_STANDBY) {
        bp_write(PWR_SAVE_CS, 0x1u);       /* release logic, rails stay off */
        opm = OPM_NORMAL;
    }
}

/* Only called in Normal. The caller sends its reply first. */
static void opm_set_off(void)
{
    waiting(1000);                         /* let the reply leave the UART */
    opm = OPM_OFF;
    bp_write(PWR_SAVE_CS, 0x1u);           /* TXM/RXM off first */
    bp_write(SW_ST_DOWN_CS, 0x0u);         /* F_SW_SHUTDOWN low -> MCU cuts power */
}

static void opmode_standby(void)
{
    opm_set_standby();
    rsPutnPort0((alt_u8 *)"\n\rMODE:STANDBY\n");
}

static void opmode_normal(void)
{
    opm_set_normal();
    rsPutnPort0((alt_u8 *)"\n\rMODE:NORMAL\n");
}

static void opmode_off(void)
{
    /* Only reached in Normal (the gate blocks OFM in Standby). */
    rsPutnPort0((alt_u8 *)"\n\rMODE:OFF\n");
    opm_set_off();
}

/* ---------------------------------------------------------------------
 *  FLAS  Fake range request (LRF 6019 manual 6.5.2). No laser, no
 *  hardware access; allowed in Standby. Same output format as LAS/MAX.
 *  Fixed values: 123 m (manual's first fake target 123.40 m), count 0x5DC.
 * ------------------------------------------------------------------- */
#define FLAS_TD   123u
#define FLAS_TDC  0x5DCu

static void fake_range(void)
{
    unsigned char out_str[32];
    sprintf((char *)out_str, "\n\rTD:%u, TDC:%x\n", FLAS_TD, FLAS_TDC);
    rsPutnPort0(out_str);
}

void debug_HANDLER(void)
{
	int	lrf_frame;
	alt_u8	i = 0;
	alt_u8	c;
	alt_u8	out_str[MAX_DBGSTR];

	if (debug_st.completed)
	{
		debug_st.completed = 0;

		while (i < MAX_DBGSTR)
		{
			c = debug_st.cmdstring[i];
			if (c == 0x0d)
			{
				debug_st.cmdline[debug_st.endindex] = '\0';
				debug_st.argv[debug_st.argc] = &debug_st.cmdline[debug_st.startindex];
				debug_st.argc++;
				break;
			} else if (c == 0x20 || c == 0x2c || c == 0x2a) // 0x20 "space" , 0x2c "," , 0x2a "*"
			{
				debug_st.cmdline[debug_st.endindex] = '\0';
				debug_st.endindex++;
				debug_st.argv[debug_st.argc] = &debug_st.cmdline[debug_st.startindex];
				debug_st.argc++;
				debug_st.startindex = debug_st.endindex;
			} else
			{
				debug_st.cmdline[debug_st.endindex] = c;
				debug_st.endindex++;
			}
			i++;
		}

		if (debug_st.cmdstring[0] == '>') lrf_host_command();	// LRF 6019 frame (see end of file)
		else if (debug_st.argc > 20)
		{
			sprintf(out_str, "\n\r Exceed over 20 space [%d]", debug_st.argc);
			rsPutnPort0(out_str);
		} else if (debug_st.endindex > 20)
		{
			sprintf(out_str, "\n\r Exceed command[%d] > 20 ", debug_st.endindex);
			rsPutnPort0(out_str);
		} else
		{
			if (0 == debug_st.argc) ;
			else if (!opmode_gate(debug_st.argv[0])) ;	// operating modes (see above)
			else if (str_cmp(debug_st.argv[0], "SBM") == 0) opmode_standby();
			else if (str_cmp(debug_st.argv[0], "NOM") == 0) opmode_normal();
			else if (str_cmp(debug_st.argv[0], "OFM") == 0) opmode_off();
			else if (str_cmp(debug_st.argv[0], "FLAS") == 0) fake_range();
			else if (str_cmp(debug_st.argv[0], "LAS") == 0) lasing_start() ;
			else if (str_cmp(debug_st.argv[0], "INIT") == 0) initialize_TXM_RXM();
			else if (str_cmp(debug_st.argv[0], "STT") == 0) test_start() ;
			else if (str_cmp(debug_st.argv[0], "MAX") == 0) max_bin_read(scan_min_cnt_arg()) ; // Find the Max distance target, MAX [hex count floor]
			else if (str_cmp(debug_st.argv[0], "ACL") == 0) acc_clear() ;
			
			else if (str_cmp(debug_st.argv[0], "CNT2") == 0) cnt_read_new();
			else if (str_cmp(debug_st.argv[0], "CNT") == 0) cnt_read() ;	
			else if (str_cmp(debug_st.argv[0], "DCLK") == 0) dac_clk() ;	
			// else if (str_cmp(debug_st.argv[0], "DINT") == 0) dac_init() ;
			else if (str_cmp(debug_st.argv[0], "DRAM") == 0) dac_sram() ;		
			//else if (str_cmp(debug_st.argv[0], "DROM") == 0) dac_rom_cp() ;
			else if (str_cmp(debug_st.argv[0], "DTRG") == 0) dac_trg() ;	
			else if (str_cmp(debug_st.argv[0], "TINT") == 0) txm_init() ;
			else if (str_cmp(debug_st.argv[0], "IPM") == 0) ipm_read() ; 
			else if (str_cmp(debug_st.argv[0], "LLOK") == 0) llock_write() ; 
			else if (str_cmp(debug_st.argv[0], "MCL") == 0) rcnt_mask_clr() ; 
			else if (str_cmp(debug_st.argv[0], "MSK") == 0) rcnt_mask() ; // '1' mask, '0' operating	
			else if (str_cmp(debug_st.argv[0], "OFS") == 0) rcv_offset() ; 		
			else if (str_cmp(debug_st.argv[0], "PDWN") == 0) pdown_write() ; 		
			else if (str_cmp(debug_st.argv[0], "PWR") == 0) power_save() ;
			else if (str_cmp(debug_st.argv[0], "RCNT") == 0) rng_cnt_read() ;				
			else if (str_cmp(debug_st.argv[0], "RNG") == 0) range_conf() ; 
			else if (str_cmp(debug_st.argv[0], "RGR") == 0) reg_read() ;
			else if (str_cmp(debug_st.argv[0], "RGW") == 0) reg_write() ;
			else if (str_cmp(debug_st.argv[0], "RST") == 0) bd_reset() ; 
			else if (str_cmp(debug_st.argv[0], "SRST") == 0) spi_reset() ;
			else if (str_cmp(debug_st.argv[0], "SPR") == 0) spi_read() ;					
			else if (str_cmp(debug_st.argv[0], "SPW") == 0) spi_write() ;					
			else if (str_cmp(debug_st.argv[0], "ASPW") == 0) {
                if (debug_st.argc == 2) ad_spi_write();
                else rsPutnPort0("\n\rASPW ARG ERR\n");
            }					
			else if (str_cmp(debug_st.argv[0], "SWD") == 0) sw_shutdown() ;				
			else if (str_cmp(debug_st.argv[0], "SWU") == 0) sw_shutdown_clr() ;
			else if (str_cmp(debug_st.argv[0], "STP") == 0) cont_stop() ;
			else if (str_cmp(debug_st.argv[0], "TMP") == 0) temp_read() ;
			else if (str_cmp(debug_st.argv[0], "RDY") == 0) {   /* 261210 debug: F_READY level */
				rsPutnPort0((alt_u8 *)(f_ready() ? "\n\rRDY:1\n" : "\n\rRDY:0\n"));
			}
			else if (str_cmp(debug_st.argv[0], "TRS") == 0) rcv_threshold() ;	
			else if (str_cmp(debug_st.argv[0], "TRST") == 0) trst_write() ; 
			else if (str_cmp(debug_st.argv[0], "TSPW") == 0) tspi_write() ;
			else if (str_cmp(debug_st.argv[0], "TSPR") == 0) tspi_read() ;		
			else if (str_cmp(debug_st.argv[0], "TST") == 0) test_define() ;	
			else if (str_cmp(debug_st.argv[0], "TXA") == 0) txm_align_uart1() ;	
			else if (str_cmp(debug_st.argv[0], "TXB") == 0) txm_beam_uart1() ;
			else if (str_cmp(debug_st.argv[0], "TXH") == 0) txm_hz_uart1() ; 
			else if (str_cmp(debug_st.argv[0], "VDT") == 0) volt_detect() ; 		
			else if (str_cmp(debug_st.argv[0], "VSN") == 0) bd_version() ; 	
			else if (str_cmp(debug_st.argv[0], "IBIT") == 0) bit_command(1u);
			else if (str_cmp(debug_st.argv[0], "PBIT") == 0) bit_command(2u);
			else if (str_cmp(debug_st.argv[0], "PDL") == 0) pulse_delay();
		}

		lrf_frame = (debug_st.cmdstring[0] == '>');	// host frames: no "->" prompt
		clear_U0struct();
		if (!lrf_frame) displayPROMPT();
	}
}

void TXM_UART1(void) //hex communication
{
	alt_u8	i = 0;
	alt_u8	b,c;
	alt_u8	out_str[MAX_TXMSTR];	
	
	if (uart1_st.completed)
	{
		rsPutcPort1(uart1_st.completed);
		uart1_st.completed = 0;
		
		while (i < MAX_TXMSTR)
		{
			b = uart1_st.cmdstring[i-1];
			c = uart1_st.cmdstring[i];
			
			if (b == 0xbb && c == 0xcc) // command end
			{					
				rsPutcPort1(0xab);
				rsPutcPort1(0xcd);
				rsPutcPort1(0xef);
				break;
			} 
			i++;
		}


		// TXM to RPB receive protocol
		// 12 bytes 
		// 0xAA, 0xDD : start 
		// 0x11, 0x01  
		// A,B(0x00),C(0x00) : 3 bytes 
		//   0x00 (ACK) : 0x?? (not confirm)
		// 0x00, 0x01, 0x30 : inner code
		// 0xBB, 0xCC : end
		
		// RPB to TXM send protocol 
		
		// Hz Mode 12 bytes 
		// start  
		//   0xAA, 0xDD  
		// Command : 2 bytes 
		//   0x10, 0x01(*)
		// data : 3 bytes 
		//   A(*), B(*)    , C(0x00) 
		//   (A : 0x00-1Hz / 0x01-3Hz / 0x02-5Hz /0x03-10Hz)
		//        (B : 0x00-single / 0x01 continue) 
		// inner code
		//   0x00, 0x01, 0x30 
		// end		
		//   0xBB, 0xCC 

		// Beam Mode 12 bytes 
		// start  
		//   0xAA, 0xDD  
		// Command : 2 bytes 
		//   0x10, 0x02(*)
		// data : 3 bytes 
		//   A(*), B(0x00), C(0x00) 
		//   (A : 0x00-Beam off / 0x01-Beam on)
		// inner code
		//   0x00, 0x01, 0x30 
		// end		
		//   0xBB, 0xCC 
		
		// Align Mode 12 bytes *** no short ready - so - need reset
		// start  
		//   0xAA, 0xDD  
		// Command : 2 bytes 
		//   0x10, 0x03(*)
		// data : 3 bytes 
		//   A(*), B(0x00), C(0x00) 
		//   (A : 0x00-Low / 0x01-Medium / 0x02-High)
		// inner code
		//   0x00, 0x01, 0x30 
		// end		
		//   0xBB, 0xCC 
		
		// f/w upgrade
		// AN3155 
		// Page size 2KB, MCU Flash size 128KB
		// Page  0 = 0x0800_0000  0x0800_07FF
		// Page  1 = 0x0800_0800  0x0800_0FFF
		
		
		clear_U1struct();
	}
}















































void acc_clear(void)
{
//	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
    
	bp_write(ACCU_DP_CLR_CS, 0x1);
//	rsPutnPort0("\n\r accu data clear!") ;
}

void bd_reset(void)
{	
	bp_write(0xdead, 0xaa) ; 	
	waiting(1000);	
}

/* ---------------------------------------------------------------------
 *  VSN: version fields of the LRF 6019 manual (6.6.2, >LM,Iv,1), one per
 *  line, in the manual's order and wording. Values come from the code and
 *  the FPGA registers; fields without a value yet are placeholders below
 *  (to be filled in later).
 * ------------------------------------------------------------------- */
#define VSN_PROD_TYPE	"TBD"
#define VSN_MCU_BOOTER	"TBD"
#define VSN_OPTIONS		"TBD"
#define VSN_SERIAL		"00000"
#define VSN_ARTICLE		"TBD"
#define VSN_HARDWARE	"RPB V1R2, RXM V1R3"
#define VSN_HARDWARE_FRAME	"RPB V1R2 / RXM V1R3"

/* Firmware build date (__DATE__ "Mmm dd yyyy") as "yyyymmdd". */
static const char *build_date_yyyymmdd(void)
{
	static const char months[] = "JanFebMarAprMayJunJulAugSepOctNovDec";
	static char out[9];
	const char *d = __DATE__;
	unsigned int m = 0u;
	while (m < 12u && !(months[m*3u] == d[0] && months[m*3u+1u] == d[1] && months[m*3u+2u] == d[2])) ++m;
	m = (m < 12u) ? m + 1u : 0u;
	out[0] = d[7]; out[1] = d[8]; out[2] = d[9]; out[3] = d[10];
	out[4] = (char)('0' + m / 10u); out[5] = (char)('0' + m % 10u);
	out[6] = (d[4] == ' ') ? '0' : d[4]; out[7] = d[5]; out[8] = '\0';
	return out;
}

#define VSN_FIELDS	8u
/* Field i (0..7) of the manual's version reply. In the >LM,Iv frame the
 * fields are separated by ',', so the hardware text uses " / " there. */
static void vsn_field(unsigned int i, int framed, char *out)
{
	switch (i) {
	case 0: sprintf(out, "Prod. Type: %s", VSN_PROD_TYPE); break;
	case 1: sprintf(out, "MCU Firmw.: %02u.%02u.%02u (%s) Date: %s", FW_VER_MAJOR, FW_VER_MINOR,
	                FW_VER_PATCH, FW_GIT_HASH, __DATE__); break;
	case 2: sprintf(out, "MCU Booter: %s", VSN_MCU_BOOTER); break;
	case 3: sprintf(out, "DSP Firmw.: %02X.%02X.%02X Date: %s",
	                bp_read(CMP_DATE_CS+1) & 0xFFu, bp_read(CMP_DATE_CS+2) & 0xFFu,
	                bp_read(CMP_DATE_CS+3) & 0xFFu, build_date_yyyymmdd()); break;
	case 4: sprintf(out, "Hardware: %s", framed ? VSN_HARDWARE_FRAME : VSN_HARDWARE); break;
	case 5: sprintf(out, "Options: %s", VSN_OPTIONS); break;
	case 6: sprintf(out, "S/N.: %s", VSN_SERIAL); break;
	default: sprintf(out, "Art.: %s", VSN_ARTICLE); break;
	}
}

static void vsn_manual_fields(void)
{
	char		field[64];
	unsigned char	out_str[80];
	unsigned int	i;

	for (i = 0u; i < VSN_FIELDS; ++i) {
		vsn_field(i, 0, field);
		sprintf((char *)out_str, "\n\r %s%s", field, (i == VSN_FIELDS - 1u) ? "\n" : "");
		rsPutnPort0(out_str) ;
	}
}

void bd_version(void)
{
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];

//	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;

	data = bp_read(CMP_DATE_CS);
	sprintf(out_str, "\r Compile Date, %08X \n", data );
	rsPutnPort0(out_str) ;	
	data = bp_read(CMP_DATE_CS+1);
	sprintf(out_str, "\r FPGA Version, %01X.", data );
	rsPutnPort0(out_str) ;	
	data = bp_read(CMP_DATE_CS+2);
	sprintf(out_str, "%01X.", data );
	rsPutnPort0(out_str) ;	
	data = bp_read(CMP_DATE_CS+3);
	sprintf(out_str, "%01X \n", data );
	rsPutnPort0(out_str) ;	
	data = bp_read(CMP_DATE_CS+4);
	sprintf(out_str, "\r PCB Version, %s \n", VSN_HARDWARE );
	rsPutnPort0(out_str) ;	
	sprintf(out_str, "\r Nios Version, %01X.%01X.%01X ", NIOS_VER_H, NIOS_VER_M, NIOS_VER_L );
	rsPutnPort0(out_str) ;	
	sprintf(out_str, "\n\r FW Version, %u.%u.%u (%s, %s %s)\n", FW_VER_MAJOR, FW_VER_MINOR,
	        FW_VER_PATCH, FW_GIT_HASH, __DATE__, __TIME__);
	rsPutnPort0(out_str) ;
	vsn_manual_fields();
	waiting(1000) ;
}

void cnt_read(void)
{
	alt_u16	i ;
	alt_u16	j ;
	alt_u16	offset_cnt_sum;
	alt_u16	offset_cnt_1;
	alt_u16	offset_cnt_2;
	
	unsigned int	data, data_a, data_b;
	unsigned int	offset_adc, offset_cnt;
	unsigned int	min_cnt;
	
	unsigned char	out_str[MAX_DBGSTR];

//	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
    rsPutnPort0("\n") ;
	
	min_cnt = (debug_st.argc > 1) ? scan_min_cnt_arg() : 4u; // Preserve CNT listing default; peak default changed separately.

	offset_adc = bp_read(OFFSET_ADC_CS) ; 
	offset_cnt = bp_read(OFFSET_CNT_CS) ; 
	offset_cnt_1 = 0xf & offset_cnt ; 
	offset_cnt_2 = (0xf & (offset_cnt>>4))*10 ; 
	offset_cnt_sum = offset_cnt_1 + offset_cnt_2 ; 
	j = offset_cnt_sum ;	

	for (i = 0; i < 7500; i++)	{
		data = bp_read(0x2000 + i) ;
		data_a = 0xffff & data;
		data_b = 0xffff & (data >> 16);
		if (offset_adc == 0xa) {
			if (data_b > min_cnt) {
			sprintf(out_str, "\n\r %d, %04X ", i*2+j, data_b) ;
			rsPutnPort0(out_str) ;
			}
			if (data_a > min_cnt) {
			sprintf(out_str, "\n\r %d, %04X ", i*2+1+j, data_a) ;
			rsPutnPort0(out_str) ;
			}
		}
		else if (offset_adc == 0xd) {
			if (data_b > min_cnt) {
			sprintf(out_str, "\n\r %d, %04X ", i*2-j, data_b) ;
			rsPutnPort0(out_str) ;
			}
			if (data_a > min_cnt) {
			sprintf(out_str, "\n\r %d, %04X ", i*2+1-j, data_a) ;
			rsPutnPort0(out_str) ;
			}
		}
	}
//    rsPutnPort0("\n") ;		
}

void cont_stop(void)
{	
	rsPutcPort1(0xAA);
	rsPutcPort1(0xDD);
	//   0xAA, 0xDD  
	// Command : 2 bytes 
	//   0x10, 0x01(*)
	rsPutcPort1(0x10);
	rsPutcPort1(0x01); // hz config
	// data : 3 bytes 
	//   A(*), B(*)    , C(0x00) 
	//   (A : 0x00-1Hz / 0x01-3Hz / 0x02-5Hz /0x03-10Hz)
	//        (B : 0x00-single / 0x01 continue) 
	// rsPutcPort1(0xa1); // A
	rsPutcPort1(0x1a); // A 1 Hz
	rsPutcPort1(0x0); // B
	rsPutcPort1(0x00); // C
	// inner code
	//   0x00, 0x01, 0x30 
	rsPutcPort1(0x00);
	rsPutcPort1(0x01);
	rsPutcPort1(0x30);
	// end		
	//   0xBB, 0xCC 
	rsPutcPort1(0xBB);
	rsPutcPort1(0xCC);
	
	bp_write(HZ_TYPE_CS, 0x1a) ; // A : 0x00-1Hz		
	waiting(1000);
	bp_write(HZ_STOP_CS, 0) ;	
	waiting(1000);
	
	max_bin_read(HIST_SCAN_MIN_CNT_DEF);
	
    

}

void dac_clk(void)
{
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];
	
	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
	if (debug_st.argc > 2)
	{
		rsPutnPort0("\n\r Invalid argument... over 1 char") ;
	} else
	{
		data = 0x3 & str32hex(debug_st.argv[1]) ;		
		bp_write(RXM_CLK_SEL_CS, data) ;
	}
}





//
void spi_dac_w(unsigned int regAddr, unsigned int regVal)
{
	unsigned int addr = 0x7fff0000 & (regAddr << 16);
	unsigned int data = addr | (0xffff & regVal);
	bp_write(SPI_CMD_REG_CS, data);
	waiting(10);
	//delay_us(100);
}

void dac_sram(void)
{
	alt_u16	i ;
	unsigned int	addr, data;
	unsigned char	out_str[MAX_DBGSTR];
	
	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
	if (debug_st.argc > 2)
	{
		rsPutnPort0("\n\r Invalid argument... over 1 char") ;
	} else
	{
		for (i = 0; i < 4096; i++)	{
			addr = 0x7fff0000 & ((0x6000 + i) << 16) ;		
			data = addr | (0xfff0 & (str32hex(debug_st.argv[1]) << 4) );		
			bp_write(SPI_CMD_REG_CS, data) ;		
			waiting(10);
		}
		
	}
}



/* LAS/INIT APD compensation in whole-degree temperature bands. Current calibrated receiver: Phlux.
 * Numeric DAC bounds are NOT breakdown-voltage limits.
 * INIT and LAS update bias; TMP only measures and STT only starts acquisition.
 */
#define APD_T_MIN_CENTI (-2000L)
#define APD_T_MAX_CENTI 7000L
#define APD_CODE_FLOOR 1040L
#define AD5683_CMD_WRITE_UPDATE 0x300000u
typedef struct {
    unsigned int code_ref;
    alt_32 k_x1000;
} apd_cal_t;
static const apd_cal_t APD_CAL = { 0x5F78u, 5308L };   /* 261210 exp/phlux-13p5: Phlux 60.32 V @25 C, 13.5 mV/C (feature line uses 6881 = 17.5 mV/C) */

/* 261209 AD5683 write (DAC + input register). VDD on DVDD_5V0 and VLOGIC on
 * +3V3_F are always on, so the code is kept while TXM/RXM are off, and the
 * FPGA passes this frame even when the RXM 3.3 V is off. A frame takes
 * about 1 us; 10 us covers it. LT3482 CTRL has a 1 ms RC (R84/C84).
 * 261209 (kunshe): every DAC write is followed by a fixed 5 ms wait. */
#define APD_BIAS_SETTLE_US 5000u
/* 261209 (kunshe): every TXM/RXM power-on is followed by a timed 5 ms wait
 * (replaces 2.5 ms + waiting(5000)/waiting(1000)). Covers the BME280 2 ms
 * start-up, so LAS/TMP read the BME280 without an extra margin. */
#define RAILS_ON_SETTLE_US 5000u

static void rails_on(void)
{
    bp_write(PWR_SAVE_CS, 0x1111u);
    usleep(RAILS_ON_SETTLE_US);
}

static void apd_dac_write(unsigned int code)
{
    bp_write(AD_SPI_CMD_REG_CS, AD5683_CMD_WRITE_UPDATE | ((code & 0xFFFFu) << 4));
    usleep(10);
    usleep(APD_BIAS_SETTLE_US);
}

static unsigned int bme280_read_byte(unsigned int reg)
{
    bp_write(TSPI_CMD_REG_CS, ((reg | 0x80u) << 8));
    usleep(50);
    return bp_read(TSPI_RD_BUF_CS) & 0xFFu;
}

/* At most five status transactions (25 ms of explicit waiting). */
static int bme280_wait_ready(void)
{
    unsigned int i;
    for (i = 0u; i < 5u; ++i) {
        unsigned int status = bme280_read_byte(0xF3u);
        if (status == 0u) return 1;
        /* Only measuring and NVM-copy bits are defined. */
        if ((status & ~0x09u) != 0u) return 0;
        usleep(5000); /* Keep bounded sensor-busy polling interval. */
    }
    return 0;
}

/* Returns success separately from temperature; never substitutes a value
 * for a failed read. TMP retains its original printable centi-C format.
 */
/* powerup_wait_us: margin before the first SPI command. TMP uses 5 ms;
 * LAS passes 0 because its rails-on step already waited 2.5 ms (BME280
 * start-up time is 2 ms max). */
static int bme280_read_centiC_wait(alt_32 *temperature, unsigned int powerup_wait_us)
{
    unsigned int msb,lsb,xlsb,adc,t1,t2raw,t3raw;
    alt_32 t2,t3;
    alt_64 delta,var1,var2,result;
    if (temperature == NULL) return 0;
    if ((bp_read(PWR_SAVE_CS) & 0x11u) != 0x11u) return 0;
    if (powerup_wait_us != 0u) usleep(powerup_wait_us);
    if (bme280_read_byte(0xD0u) != 0x60u) return 0;
    if (!bme280_wait_ready()) return 0;

    t1 = bme280_read_byte(0x88u);
    t1 |= bme280_read_byte(0x89u) << 8;
    t2raw = bme280_read_byte(0x8Au);
    t2raw |= bme280_read_byte(0x8Bu) << 8;
    t3raw = bme280_read_byte(0x8Cu);
    t3raw |= bme280_read_byte(0x8Du) << 8;
    if (t1 == 0u || t1 == 0xFFFFu || t2raw == 0u) return 0;
    t2 = (alt_16)t2raw;
    t3 = (alt_16)t3raw;

    /* Temperature x1 forced conversion; pressure/humidity disabled.
     * ctrl_hum takes effect on the subsequent ctrl_meas write.
     */
    bp_write(TSPI_CMD_REG_CS, 0x7200u);
    usleep(50);
    bp_write(TSPI_CMD_REG_CS, 0x7421u);
    usleep(5000); /* Conversion wait, separate from SPI transaction time. */
    if (!bme280_wait_ready()) return 0;
    /* Forced mode must have returned to sleep with temperature x1 set. */
    if (bme280_read_byte(0xF4u) != 0x20u) return 0;
    msb = bme280_read_byte(0xFAu);
    lsb = bme280_read_byte(0xFBu);
    xlsb = bme280_read_byte(0xFCu);
    adc = (msb << 12) | (lsb << 4) | (xlsb >> 4);
    if (adc == 0u || adc == 0xFFFFFu || adc == 0x80000u) return 0;
    if (bme280_read_byte(0xD0u) != 0x60u) return 0;
    /* Reject inconsistent trim data; do not smooth or substitute temperature. */
    if (bme280_read_byte(0x88u) != (t1 & 255u) ||
        bme280_read_byte(0x89u) != (t1 >> 8) ||
        bme280_read_byte(0x8Au) != (t2raw & 255u) ||
        bme280_read_byte(0x8Bu) != (t2raw >> 8) ||
        bme280_read_byte(0x8Cu) != (t3raw & 255u) ||
        bme280_read_byte(0x8Du) != (t3raw >> 8)) return 0;

    delta = (alt_64)(adc >> 3) - ((alt_64)t1 * 2);
    var1 = (delta * t2) >> 11;
    delta = (alt_64)(adc >> 4) - t1;
    var2 = (((delta * delta) >> 12) * t3) >> 14;
    result = ((var1 + var2) * 5 + 128) >> 8;
    /* Sensor range check; APD profile range is checked separately. */
    if (result < -4000 || result > 8500) return 0;
    *temperature = (alt_32)result;
    return 1;
}

int bme280_read_centiC(alt_32 *temperature)
{
    return bme280_read_centiC_wait(temperature, 5000u);
}

int apd_dac_code(alt_32 t_centi, unsigned int *code_out)
{
    alt_64 product,delta,code;
    if (code_out == NULL || t_centi < APD_T_MIN_CENTI ||
        t_centi > APD_T_MAX_CENTI) return 0;
    if (APD_CAL.code_ref < APD_CODE_FLOOR || APD_CAL.code_ref > 0xFFFFu ||
        APD_CAL.k_x1000 <= 0) return 0;
    /* Floor to the lower whole degree, including below 25 C and below 0 C.
     * 25.00..25.99 C => base; 26.00..26.99 C => +one calibrated step. */
    delta = (alt_64)t_centi - 2500;
    delta = ((delta >= 0) ? delta / 100 : -((-delta + 99) / 100)) * 100;
    product = (alt_64)APD_CAL.k_x1000 * delta;
    code = (alt_64)APD_CAL.code_ref +
        ((product >= 0) ? (product + 50000) / 100000 :
                          (product - 50000) / 100000);
    if (code < APD_CODE_FLOOR) code = APD_CODE_FLOOR;
    if (code > 65535) code = 65535;
    *code_out = (unsigned int)code;
    return 1;
}

void temp_read(void)
{
    alt_32 temperature;
    unsigned char text[32];
    unsigned int powered_here = bp_read(PWR_SAVE_CS) != 0x1111u;

    if (powered_here) rails_on();          /* 5 ms */
    if (!bme280_read_centiC_wait(&temperature, 0u)) {
        if (powered_here) bp_write(PWR_SAVE_CS, 1u);
        rsPutnPort0("\n\rTEMP ERR\n");
        return;
    }
    if (powered_here) bp_write(PWR_SAVE_CS, 1u);   /* TMP switched the rails on: switch them off again */
    sprintf((char *)text, "\n\rT:%ld\n", (long)temperature);
    rsPutnPort0(text);
}

/* Read the countdown timer used for the accumulation timeout. */
static alt_u32 accumulation_timer_snap(void)
{
    alt_u32 lo,hi;
    IOWR_ALTERA_AVALON_TIMER_SNAPL(TIMESTAMP_TIMER_BASE,0);
    lo=IORD_ALTERA_AVALON_TIMER_SNAPL(TIMESTAMP_TIMER_BASE)&0xffffu;
    hi=IORD_ALTERA_AVALON_TIMER_SNAPH(TIMESTAMP_TIMER_BASE)&0xffffu;
    return (hi<<16)|lo;
}


void lasing_start(void)
{
    alt_32 temperature;
    unsigned int code;

    /* 261209 LAS: TXM/RXM on, 5 ms, BME280, compensated code, 5 ms,
     * TXM ready + packet, lase, TXM/RXM off, print T/V and TD/TDC.
     * The DAC keeps the compensated code afterwards. LT3482 SHDN is not
     * touched (FPGA logic, as in 8963610). */
    unsigned int r_on, r_pkt, r_trg, r_end;   /* 261210 F_READY samples */

    las_rails_on();
    r_on = f_ready();                         /* 5 ms after TXM/RXM on */
    if (!bme280_read_centiC_wait(&temperature, 0u) || !apd_dac_code(temperature, &code)) {
        bp_write(PWR_SAVE_CS, 1u);
        rsPutnPort0("\n\rTEMP ERR\n");
        return;
    }
    apd_dac_write(code);                      /* + 5 ms */
    r_pkt = f_ready();                        /* before TXM ready poll + packet */
    if (!las_txm_start()) return;             /* TXM ERR: rails already off */
    r_trg = f_ready();                        /* just before TEST_START */
    if (accumulate()) {
        unsigned char text[48];
        r_end = f_ready();                    /* after the sequence, rails still on */
        /* 261209: rails off first (max_bin_read does the same), so the
         * print does not keep TXM/RXM on. Line 1: measured BME280
         * temperature (centi-C) and the DAC code applied for this LAS. */
        bp_write(PWR_SAVE_CS, 1u);
        /* 261210 debug: R:<on><before packet><before trigger><during><end> */
        sprintf((char *)text, "\n\rT:%ld V:%04X R:%u%u%u%u%u\n", (long)temperature, code,
                r_on, r_pkt, r_trg, las_rdy_seen, r_end);
        rsPutnPort0(text);
        max_bin_read(HIST_SCAN_MIN_CNT_DEF);                  /* TD/TDC line */
    }
}

void dac_trg(void)
{		
	bp_write(RXM_NIOS_TRG, 0x0) ;
}

void ipm_read(void)
{
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r IPM read test!") ;

	if (debug_st.argc > 3)
	{
		rsPutnPort0("\n\r Invalid argument... over 2 char") ;
	} else
	{	if (str_cmp(debug_st.argv[1], "R") == 0)
		{	data = bp_read(IPM_ADC_CS) ;
			sprintf(out_str, "\n\rIPM, %08X", data) ;
			rsPutnPort0(out_str) ;
		}
	}	
}

void llock_write(void)
{
	unsigned int	data;

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r i L lock write !") ;

	if (debug_st.argc > 2)
	{
		rsPutnPort0("\n\r Invalid argument... over 1 char") ;
	} else
	{
		data = 0x1 & str32hex(debug_st.argv[1]) ;		
		bp_write(L_LOCK_CS, data) ;
	}
}

void pdown_write(void)
{
	unsigned int	data;

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r i p down write !") ;

	if (debug_st.argc > 2)
	{
		rsPutnPort0("\n\r Invalid argument... over 1 char") ;
	} else
	{
		data = 0x1 & str32hex(debug_st.argv[1]) ;		
		bp_write(PDOWN_CS, data) ;
	}
}

void range_conf(void)
{
	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r Range Setting!") ;

	if (debug_st.argc > 3)
	{
		rsPutnPort0("\n\r Invalid argument... over 3 char") ;
	} else
	{
		bp_write(RANGE_ST_CS, str32hex(debug_st.argv[1])) ; 
		bp_write(RANGE_END_CS, str32hex(debug_st.argv[2])) ; 
	}
}

/* ---------------------------------------------------------------------
 *  cnt_read_new() strict-bounds variant of cnt_read
 *  Window: 22 <= bin <= 14950, EXCLUDING notch 12281..12287
 *          (word loop i = 11 .. 7475, with per-half-word filter)
 *  Matches the bin window used by max_bin_read so CNT and MAX agree.
 *  Ignored: bins 0..21 (near-field clutter), 12281..12287 (notch),
 *           and 14951+ (far-field tail).
 *  Behaviour otherwise identical to legacy cnt_read: streams every
 *  bin with count > 8 (noise floor) out UART0 with BCD-decoded offset.
 * ------------------------------------------------------------------- */
void cnt_read_new(void)
{
	alt_u16	i ;
	alt_u16	j ;
	alt_u16	offset_cnt_sum;
	alt_u16	offset_cnt_1;
	alt_u16	offset_cnt_2;

	unsigned int	data, data_a, data_b;
	unsigned int	offset_adc, offset_cnt;
	unsigned int	bin_b, bin_a;
	int             b_ok, a_ok;

	unsigned char	out_str[MAX_DBGSTR];

    rsPutnPort0("\n") ;

	offset_adc = bp_read(OFFSET_ADC_CS) ;
	offset_cnt = bp_read(OFFSET_CNT_CS) ;
	offset_cnt_1 = 0xf & offset_cnt ;
	offset_cnt_2 = (0xf & (offset_cnt>>4))*10 ;
	offset_cnt_sum = offset_cnt_1 + offset_cnt_2 ;
	j = offset_cnt_sum ;

	/* Strict-bounds window: bins 22..14950 minus notch 12281..12287. */
	/* Lower bound 22 is word-aligned via i>=11; upper bound and notch */
	/* are not word-aligned, so each half-word is filtered explicitly. */
	/* Amplitude threshold: ignore bins with count <= 8 (noise floor). */
	for (i = 11; i < 7476; i++)	{
		data = bp_read(0x2000 + i) ;
		data_a = 0xffff & data;
		data_b = 0xffff & (data >> 16);

		bin_b = (unsigned int)i * 2u;
		bin_a = bin_b + 1u;
		b_ok = (bin_b <= 14950u) && !(bin_b >= 12281u && bin_b <= 12287u);
		a_ok = (bin_a <= 14950u) && !(bin_a >= 12281u && bin_a <= 12287u);

		if (offset_adc == 0xa) {
			if (b_ok && data_b > 8) {
			sprintf(out_str, "\n\r %d, %04X ", i*2+j, data_b) ;
			rsPutnPort0(out_str) ;
			}
			if (a_ok && data_a > 8) {
			sprintf(out_str, "\n\r %d, %04X ", i*2+1+j, data_a) ;
			rsPutnPort0(out_str) ;
			}
		}
		else if (offset_adc == 0xd) {
			if (b_ok && data_b > 8) {
			sprintf(out_str, "\n\r %d, %04X ", i*2-j, data_b) ;
			rsPutnPort0(out_str) ;
			}
			if (a_ok && data_a > 8) {
			sprintf(out_str, "\n\r %d, %04X ", i*2+1-j, data_a) ;
			rsPutnPort0(out_str) ;
			}
		}
	}
}




/* ---------------------------------------------------------------------
 *  initialize_TXM_RXM
 *  Initialize RXM
 *  Initialize TXM
 * ------------------------------------------------------------------- */
/* 261209: split in two so LAS can read the BME280 and set the bias
 * between rails-on and the TXM start. */
static int prepare_single_shot(void)
{
    las_rails_on();
    return las_txm_start();
}

static void las_rails_on(void)
{
    acc_clear();
    waiting(1000);
    if ((bp_read(PWR_SAVE_CS) & 0x1000u) == 0u)
        bp_write(TXM_UART_ST_CS, 0u);
    rails_on();                            /* 5 ms (BME280 SPI hold 2 ms) */
    /* 261209: no APD DAC write here; the caller sets the bias. */
}

static int las_txm_start(void)
{
    static const unsigned char packet[] = {
        0xAA, 0xDD, 0x10, 0x01, 0x1A, 0x00,
        0x00, 0x00, 0x01, 0x30, 0xBB, 0xCC
    };
    unsigned int i;

    for (i = 0; i < 1023u; ++i)
        if (bp_read(TXM_UART_ST_CS) == 0x79u) break;
    if (i == 1023u) {
        bp_write(PWR_SAVE_CS, 1u);
        rsPutnPort0("\n\rTXM ERR\n");
        return 0;
    }

    waiting(5100);
    for (i = 0; i < sizeof(packet); ++i) rsPutcPort1(packet[i]);
    bp_write(HZ_TYPE_CS, 0x1Au);
    waiting(9999);
    return 1;
}

/* ---------------------------------------------------------------------
 *  IBIT / PBIT  (ported from 261203_BOOTING_NOM_BIAS_ON_OFF lrf_bit.c)
 *  Run only on command. Rails off (PWR_SAVE_CS = 1): power TXM/RXM,
 *  write the 25 C APD reference, test, power off again. Rails already
 *  on (0x1111, e.g. after STT/TMP): test and leave them on.
 *  Blocked in Standby by the operating-mode gate.
 *
 *  LTC2990 single conversion of all channels (mode 0x1F), 70 ms wait,
 *  read, then continuous mode stopped again (0x5F).
 *  IBIT byte: 7 VCC 3.3 V | 6 VBAT (V4) | 5 Rx board (V2 and V3)
 *             4 RAM | 3 flash | 2 RFC | 1 EEPROM | 0 GO (all others 1)
 *     Bits 3..1 are NOT tested and always read 1: no flash access yet,
 *     RFC not fitted, no EEPROM. A real flash test is planned.
 *  RAM: 1 KB pattern test of a static buffer AND a March C- test of the
 *     free Nios memory between the heap end and 1 KB below the stack
 *     pointer (margin for interrupts). Size tested is printed as RAM:n.
 *  PBIT bytes: test1 = UV/OV bits (7 VCC, 6/5 V4 UV/OV, 4/3 V2, 2/1 V3,
 *     0 V1 UV); test2 = 0xFE | GO.
 * ------------------------------------------------------------------- */
extern void usec_timer_start(void);
extern alt_32 usec_timer_snap(void);

enum { LTC_TEMP, LTC_V1, LTC_V2, LTC_V3, LTC_V4, LTC_VCC, LTC_CHANNELS };
typedef struct { short count[LTC_CHANNELS]; unsigned char ok[LTC_CHANNELS]; } ltc_sample;
static volatile alt_u32 bit_ram[256];
static unsigned int bit_ram_tested_bytes;
#define VCC_UV 2065
#define VCC_OV 3145
#define V1_UV 7373
#define V2_UV 7749
#define V2_OV 8565
#define V3_UV 7783
#define V3_OV 8601
#define V4_UV 7783
#define V4_OV 8601
#define BIT_STACK_MARGIN 1024u

static void ltc_write_mode(unsigned int mode)
{
    /* Existing bridge sends WT twice: CONTROL then TRIGGER. */
    bp_write(LTC2990_WT_CS, mode);
    waiting(1000);
    bp_write(LTC2990_WID_CS, 0u);
    waiting(1000);
    bp_write(LTC2990_CMD_CS, 0x9801u);
    waiting(1000);
    bp_write(LTC2990_WID_CS, 1u);
    waiting(1000);
}

static unsigned int ltc_read_byte(unsigned int reg)
{
    bp_write(LTC2990_CMD_CS, 0x9800u | reg);
    waiting(1000);
    return bp_read(LTC2990_RD_CS) & 0xFFu;
}

static void ltc_read_all(ltc_sample *s)
{
    unsigned int ch, attempt, m1, m2, low, word;
    bp_write(LTC2990_WID_CS, 1u);
    waiting(1000);
    for (ch = 0u; ch < LTC_CHANNELS; ++ch) {
        s->count[ch] = 0;
        s->ok[ch] = 0u;
        for (attempt = 0u; attempt < 3u; ++attempt) {
            m1 = ltc_read_byte(0x04u + ch * 2u);
            low = ltc_read_byte(0x05u + ch * 2u);
            m2 = ltc_read_byte(0x04u + ch * 2u);
            if ((m1 & 0x7Fu) != (m2 & 0x7Fu)) continue;
            word = ((m1 & 0x7Fu) << 8) | low;
            if (ch == LTC_TEMP) {
                s->count[ch] = (int)(word & 0x1FFFu);
                if (word & 0x1000u) s->count[ch] -= 0x2000;
            } else {
                s->count[ch] = (word & 0x4000u) ? 0 : (int)(word & 0x3FFFu);
            }
            s->ok[ch] = 1u;
            break;
        }
    }
}

/* March C-: up w0; up r0,w1; up r1,w0; down r0,w1; down r1,w0; down r0;
 * then an address-dependent pattern. Destroys the region's contents. */
static int ram_march(volatile alt_u32 *p, unsigned int n)
{
    unsigned int i;
    for (i = 0; i < n; ++i) p[i] = 0u;
    for (i = 0; i < n; ++i) { if (p[i] != 0u) return 0; p[i] = 0xFFFFFFFFu; }
    for (i = 0; i < n; ++i) { if (p[i] != 0xFFFFFFFFu) return 0; p[i] = 0u; }
    for (i = n; i-- > 0u;) { if (p[i] != 0u) return 0; p[i] = 0xFFFFFFFFu; }
    for (i = n; i-- > 0u;) { if (p[i] != 0xFFFFFFFFu) return 0; p[i] = 0u; }
    for (i = n; i-- > 0u;) if (p[i] != 0u) return 0;
    for (i = 0; i < n; ++i) p[i] = ((alt_u32)&p[i]) ^ 0xA5A5A5A5u;
    for (i = 0; i < n; ++i) if (p[i] != (((alt_u32)&p[i]) ^ 0xA5A5A5A5u)) return 0;
    for (i = 0; i < n; ++i) p[i] = 0u;
    return 1;
}

/* Free memory between the heap end and BIT_STACK_MARGIN below the stack. */
static int ram_test_free(unsigned int *bytes)
{
    volatile char sp_probe = 0;
    void *brk = sbrk(0);
    alt_u32 lo, hi;
    *bytes = 0u;
    if (brk == (void *)-1) return 0;
    lo = ((alt_u32)brk + 3u) & ~3u;
    hi = ((alt_u32)&sp_probe - BIT_STACK_MARGIN) & ~3u;
    if (hi <= lo + 64u) return 0;          /* no usable gap: report failure */
    *bytes = hi - lo;
    return ram_march((volatile alt_u32 *)lo, (hi - lo) / 4u);
}

static int ram_test(void)
{
    unsigned int bytes;
    int ok = ram_march(bit_ram, 256u);
    ok = ram_test_free(&bytes) && ok;
    bit_ram_tested_bytes = bytes + sizeof(bit_ram);
    return ok;
}

static int uv_ok(const ltc_sample *s, unsigned int ch, int uv)
{
    return s->ok[ch] && s->count[ch] >= uv;
}

static int ov_ok(const ltc_sample *s, unsigned int ch, int ov)
{
    return s->ok[ch] && s->count[ch] <= ov;
}

static int in_range(const ltc_sample *s, unsigned int ch, int uv, int ov)
{
    return uv_ok(s, ch, uv) && ov_ok(s, ch, ov);
}

static unsigned int ibit_eval(const ltc_sample *s)
{
    unsigned int result = 0x0Eu; /* Flash not tested, RFC not fitted, no EEPROM. */
    if (in_range(s, LTC_VCC, VCC_UV, VCC_OV)) result |= 0x80u;
    if (in_range(s, LTC_V4, V4_UV, V4_OV)) result |= 0x40u;
    if (in_range(s, LTC_V2, V2_UV, V2_OV) &&
        in_range(s, LTC_V3, V3_UV, V3_OV)) result |= 0x20u;
    if (ram_test()) result |= 0x10u;
    if (result == 0xFEu) result |= 1u;
    return result;
}

static void pbit_eval(const ltc_sample *s, unsigned int *test1, unsigned int *test2)
{
    unsigned int result = 0u;
    if (in_range(s, LTC_VCC, VCC_UV, VCC_OV)) result |= 0x80u;
    if (uv_ok(s, LTC_V4, V4_UV)) result |= 0x40u;
    if (ov_ok(s, LTC_V4, V4_OV)) result |= 0x20u;
    if (uv_ok(s, LTC_V2, V2_UV)) result |= 0x10u;
    if (ov_ok(s, LTC_V2, V2_OV)) result |= 0x08u;
    if (uv_ok(s, LTC_V3, V3_UV)) result |= 0x04u;
    if (ov_ok(s, LTC_V3, V3_OV)) result |= 0x02u;
    if (uv_ok(s, LTC_V1, V1_UV)) result |= 0x01u;
    *test1 = result;
    *test2 = 0xFEu | (result == 0xFFu ? 1u : 0u);
}

typedef struct {
    unsigned int ibit, pbit1, pbit2;   /* result bytes */
    int temp;                          /* LTC2990 internal sensor, 1/16 C */
    int temp_ok;
} bit_result;

/* which: 1 = IBIT, 2 = PBIT. One LTC2990 sample, no output. */
static void bit_run(unsigned int which, bit_result *r)
{
    ltc_sample sample;
    alt_u32 start;
    usec_timer_start();
    ltc_write_mode(0x1Fu);
    start = (alt_u32)usec_timer_snap();
    while ((alt_u32)(start - (alt_u32)usec_timer_snap()) < 3500000u) { } /* 70 ms */
    ltc_read_all(&sample);
    r->ibit = r->pbit1 = r->pbit2 = 0u;
    if (which == 1u) r->ibit = ibit_eval(&sample);
    else pbit_eval(&sample, &r->pbit1, &r->pbit2);
    r->temp = sample.count[LTC_TEMP];
    r->temp_ok = sample.ok[LTC_TEMP];
    ltc_write_mode(0x5Fu);
}

/* Shared by the console (IBIT/PBIT) and >LM,Tb,x.
 * Returns 0 when the power state is unknown (nothing touched). */
static int bit_execute(unsigned int which, bit_result *r)
{
    unsigned int power = bp_read(PWR_SAVE_CS);
    if (power == 0x1111u) {                /* already powered: leave it on */
        bit_run(which, r);
        return 1;
    }
    if (power != 1u) return 0;             /* unknown partial state: do not touch */
    rails_on();                            /* 5 ms */
    /* 261209: APD DAC left as it is (set at boot / by LAS). */
    bit_run(which, r);
    bp_write(PWR_SAVE_CS, 1u);
    return 1;
}

static void bit_command(unsigned int which)
{
    bit_result r;
    unsigned char line[48];
    if (!bit_execute(which, &r)) {
        rsPutnPort0((alt_u8 *)"\n\rBIT PWR ERR\n");
        return;
    }
    if (which == 1u) {
        sprintf((char *)line, "\n\rRAM:%u\n", bit_ram_tested_bytes);
        rsPutnPort0(line);
        sprintf((char *)line, "\n\rIBIT:%02X\n", r.ibit);
    } else {
        sprintf((char *)line, "\n\rPBIT:%02X,%02X\n", r.pbit1, r.pbit2);
    }
    rsPutnPort0(line);
}

/* ---------------------------------------------------------------------
 *  PDL  Lasing pulse synch delay request (TXM protocol 4-1 / 4-2)
 *  Request : AA DD 11 23 00 00 00 00 01 30 BB CC
 *  Reply   : AA DD 11 03 00 00 00 <count 2B, big endian> <ASCII ns> BB CC
 *            e.g. ... 00 05 '1' '.' '2' '3' '4' ...  ->  1.234 ns
 *  Only read and printed for now ("PDL:1.234 ns"); not yet used in the
 *  range calculation. TXM/RXM are powered for the request (25 C APD
 *  reference written as in INIT) and powered off again if they were off.
 *  A frame with command 11 23 is the shape of our own request (count 1,
 *  text "0"); it is skipped as a possible echo, never taken as a delay.
 *  Errors: PDL ERR:1 power state, 2 no TXM ready (0x79), 3 no reply,
 *  4 bad reply; the raw bytes received are printed after an error.
 * ------------------------------------------------------------------- */
#define PDL_READY_TIMEOUT_TICKS  25000000u   /* 500 ms at 50 MHz */
#define PDL_REPLY_TIMEOUT_TICKS  10000000u   /* 200 ms */
#define PDL_MAX_TEXT             16u

static void pdl_dump_raw(void)
{
    unsigned char text[8];
    unsigned int i, n = uart1_st.string_cnt;
    if (n > 40u) n = 40u;
    rsPutnPort0((alt_u8 *)"\n\rPDL RAW:");
    for (i = 0u; i < n; ++i) {
        sprintf((char *)text, " %02X", uart1_st.cmdstring[i]);
        rsPutnPort0(text);
    }
    rsPutnPort0((alt_u8 *)"\n");
}

/* 0 = delay text copied, 1 = echo of our request (skip), 2 = bad frame */
static int pdl_parse(char *out)
{
    const unsigned char *f = uart1_st.cmdstring;
    unsigned int n = uart1_st.string_cnt, s, cnt, i;

    for (s = 0u; s + 1u < n; ++s)                    /* find AA DD */
        if (f[s] == 0xAAu && f[s + 1u] == 0xDDu) break;
    if (s + 11u > n) return 2;
    if (f[s + 2u] != 0x11u) return 2;
    if (f[s + 3u] == 0x23u) return 1;
    if (f[s + 3u] != 0x03u) return 2;
    cnt = ((unsigned int)f[s + 7u] << 8) | f[s + 8u];
    if (cnt == 0u || cnt > PDL_MAX_TEXT || s + 9u + cnt + 2u > n) return 2;
    if (f[s + 9u + cnt] != 0xBBu || f[s + 10u + cnt] != 0xCCu) return 2;
    for (i = 0u; i < cnt; ++i) {
        unsigned char c = f[s + 9u + i];
        if (!((c >= '0' && c <= '9') || c == '.')) return 2;
        out[i] = (char)c;
    }
    out[cnt] = '\0';
    return 0;
}

/* Shared by the console (PDL) and >LM,Pd. Returns 0 and the delay text,
 * or the error code 1..4 (see above). No output. */
static unsigned int pdl_read(char *delay)
{
    static const unsigned char request[] = {
        0xAA, 0xDD, 0x11, 0x23, 0x00, 0x00, 0x00, 0x00, 0x01, 0x30, 0xBB, 0xCC };
    unsigned int power = bp_read(PWR_SAVE_CS), powered_here = 0u, i, err = 0u;
    alt_u32 start;
    int r;

    if (power != 1u && power != 0x1111u) return 1u;
    usec_timer_start();
    if (power == 1u) {                          /* TXM off: power up, wait for 0x79 */
        bp_write(TXM_UART_ST_CS, 0u);
        rails_on();                             /* 5 ms */
        powered_here = 1u;
        /* 261209: APD DAC left as it is (no bias change for PDL). */
        start = (alt_u32)usec_timer_snap();
        while (bp_read(TXM_UART_ST_CS) != 0x79u) {
            if ((alt_u32)(start - (alt_u32)usec_timer_snap()) >= PDL_READY_TIMEOUT_TICKS) { err = 2u; break; }
        }
        if (!err) waiting(5100);                /* TXM needs ~14 ms after ready */
    }
    if (!err) {
        clear_U1struct();                       /* drop the 0x79 and old bytes */
        for (i = 0u; i < sizeof(request); ++i) rsPutcPort1(request[i]);
        start = (alt_u32)usec_timer_snap();
        for (;;) {
            if (uart1_st.completed) {
                r = pdl_parse(delay);
                if (r == 0) break;
                if (r == 1) { clear_U1struct(); continue; }   /* echo: keep waiting */
                err = 4u; break;
            }
            if ((alt_u32)(start - (alt_u32)usec_timer_snap()) >= PDL_REPLY_TIMEOUT_TICKS) { err = 3u; break; }
        }
    }
    if (powered_here) bp_write(PWR_SAVE_CS, 1u);
    return err;
}

static void pulse_delay(void)
{
    char delay[PDL_MAX_TEXT + 1u];
    unsigned char line[48];
    unsigned int err = pdl_read(delay);

    if (err) {
        sprintf((char *)line, "\n\rPDL ERR:%u\n", err);
        rsPutnPort0(line);
        if (err >= 3u) pdl_dump_raw();
        return;
    }
    sprintf((char *)line, "\n\rPDL:%s ns\n", delay);
    rsPutnPort0(line);
}

/* 261209 Power-on sequence, called by main() right after '>'. The Nios is
 * held in reset until the FPGA logic reset (bd_rst_n, 1.5 s) has ended, so
 * every register write here takes effect.
 * 1. TXM/RXM on, wait 2.5 ms.
 * 2. Write the 25 C APD code.
 * 3. Run IBIT and PBIT; print RAM:n and IBIT:xx (PBIT not printed).
 * 4. TXM/RXM off. The DAC keeps the 25 C code. SHDN is FPGA logic. */
void apd_bias_startup(void)
{
    bit_result r, rp;
    unsigned char line[48];

    if (bp_read(PWR_SAVE_CS) != 1u) {      /* unexpected power state */
        rsPutnPort0((alt_u8 *)"\n\rBIT PWR ERR\n");
        return;
    }
    rails_on();                            /* 5 ms */
    apd_dac_write(APD_CAL.code_ref);       /* + 5 ms */
    bit_run(1u, &r);                       /* IBIT */
    bit_run(2u, &rp);                      /* PBIT, result not printed */
    bp_write(PWR_SAVE_CS, 1u);
    sprintf((char *)line, "\n\rRAM:%u\n", bit_ram_tested_bytes);
    rsPutnPort0(line);
    sprintf((char *)line, "\n\rIBIT:%02X\n", r.ibit);
    rsPutnPort0(line);
}

void initialize_TXM_RXM(void)
{
    unsigned char text[32];
    if (!prepare_single_shot()) return;
    /* 261209: INIT writes the 25 C code (SHDN is FPGA logic). */
    apd_dac_write(APD_CAL.code_ref);       /* + 5 ms */
    sprintf((char *)text, "\n\rDAC:%04X, TXM: 1hz Single,\n", APD_CAL.code_ref);
    rsPutnPort0(text);
}

void rng_cnt_read(void)
{
	alt_u16	i ;
	
	unsigned int	range_st, range_end;
	alt_u16	range_st_1;
	alt_u16	range_st_2;
	alt_u16	range_st_3;
	alt_u16	range_st_4;
	alt_u16	range_st_5;
	alt_u16	range_st_sum;
	alt_u16	range_end_1;
	alt_u16	range_end_2;
	alt_u16	range_end_3;
	alt_u16	range_end_4;
	alt_u16	range_end_5;
	alt_u16	range_end_sum;	
	
	unsigned int range_list_cnt;
	alt_u16	range_list_cnt_1;
	alt_u16	range_list_cnt_2;
	alt_u16	range_list_cnt_sum;
	alt_u16	cnt = 0;
	
	unsigned int	offset_adc, offset_cnt;
	alt_u16	j ;
	unsigned char	out_str[MAX_DBGSTR];

	unsigned int	data, data_a, data_b;
	
	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
	
    rsPutnPort0("rng_cnt_read! \n") ;
	
	range_st = 0xfffff & bp_read(RANGE_ST_CS) ; 
	range_st_1 = (0xf & range_st) ; 
	range_st_2 = (0xf & (range_st>>4))*10 ; 
	range_st_3 = (0xf & (range_st>>8))*100 ; 
	range_st_4 = (0xf & (range_st>>12))*1000 ; 
	range_st_5 = (0xf & (range_st>>16))*10000 ; 
	range_st_sum = (range_st_5 + range_st_4 + range_st_3 + range_st_2 + range_st_1)/2;

	range_end = 0xfffff & bp_read(RANGE_END_CS) ; 
	range_end_1 =  (0xf & range_end) ; 
	range_end_2 = (0xf & (range_end>>4))*10 ; 
	range_end_3 = (0xf & (range_end>>8))*100 ; 
	range_end_4 = (0xf & (range_end>>12))*1000 ; 
	range_end_5 = (0xf & (range_end>>16))*10000 ; 
	range_end_sum = (range_end_5 + range_end_4 + range_end_3 + range_end_2 + range_end_1)/2;
	
	range_end = 0xfffff & bp_read(RANGE_END_CS) ; 

	range_list_cnt = 0xff & bp_read(RANGE_END_CS) ; 
	range_list_cnt_1 = 0xf & range_list_cnt ; 
	range_list_cnt_2 = (0xf & (range_list_cnt>>4))*10 ; 
	range_list_cnt_sum = range_list_cnt_1 + range_list_cnt_2;
	
	offset_adc = bp_read(OFFSET_ADC_CS) ; 
	offset_cnt = bp_read(OFFSET_CNT_CS) ; 
	j = (0xff & offset_cnt) ;

	for (i = range_st_sum; i < range_end_sum; i++)	{
		data = bp_read(0x2000 + i) ;
		data_a = 0xffff & data;
		data_b = 0xffff & (data >> 16);
		if (offset_adc == 0xa) {
			if (data_b != 0x0) {
				sprintf(out_str, "\n\r %d, %04X ", i*2+j, data_b) ;
				rsPutnPort0(out_str) ;							
				cnt ++;
				if (cnt == 1) bp_write(INTV_80M_TIME_CS, 0xa);
				else if (cnt == range_list_cnt_sum) break;
			}
			if (data_a != 0x0) {
				sprintf(out_str, "\n\r %d, %04X ", i*2+1+j, data_a) ;
				rsPutnPort0(out_str) ;						
				cnt ++;
				if (cnt == 1) bp_write(INTV_80M_TIME_CS, 0xa);
				else if (cnt == range_list_cnt_sum) break;
			}
		}
		else if (offset_adc == 0xd) {
			if (data_b != 0x0) {
				sprintf(out_str, "\n\r %d, %04X ", i*2-j, data_b) ;
				rsPutnPort0(out_str) ;						
				cnt ++;
				if (cnt == 1) bp_write(INTV_80M_TIME_CS, 0xa);
				else if (cnt == range_list_cnt_sum) break;
			}
			if (data_a != 0x0) {
				sprintf(out_str, "\n\r %d, %04X ", i*2+1-j, data_a) ;
				rsPutnPort0(out_str) ;							
				cnt ++;
				if (cnt == 1) bp_write(INTV_80M_TIME_CS, 0xa);
				else if (cnt == range_list_cnt_sum) break;
			}
		}
	}

    displayPROMPT();
}

/* ---------------------------------------------------------------------
 *  max_bin_read()  strict-bounds variant
 *  Window: 22 <= bin <= 14950, EXCLUDING notch 12281..12284
 *  Amplitude floor: bins with count <= 8 are ignored (noise).
 *  Reports the index of the highest amplitude bin in window.
 *  Output is post-offset (matches cnt_read / rng_cnt_read convention).
 *  Ignored: bins 0..21, 12281..12287 (notch), and 14951+.
 *  Lower bound is word-aligned via i>=11; upper bound and notch are
 *  enforced by an explicit per-half-word filter inside the loop.
 * ------------------------------------------------------------------- */
 /* Count floor for MAX / LAS: optional hex argument (argv[1]),
 * HIST_SCAN_MIN_CNT_DEF when the command is typed without one. */
unsigned int scan_min_cnt_arg(void)
{
	if (debug_st.argc > 1) return (unsigned int)str32hex(debug_st.argv[1]);
	return HIST_SCAN_MIN_CNT_DEF;
}

void max_bin_read(unsigned int min_cnt)
{
    unsigned int   offset_adc, offset_cnt;
    unsigned int   j;
    unsigned int   i;
    unsigned int   data, data_a, data_b;
    unsigned int   bin_b, bin_a;
    unsigned int   max_cnt;
    unsigned int   max_idx ;
    unsigned char  out_str[MAX_DBGSTR];

    /* --- 1. Offset calibration ------------------------------------ */
//    offset_adc = bp_read(OFFSET_ADC_CS);
//    offset_cnt = bp_read(OFFSET_CNT_CS);
//   j          = (0xffu & offset_cnt); // COMMENTED 260813

    /* --- 2. End-of-shot: drop RXM a58Dnd TXM rails ------------------- */
    bp_write(PWR_SAVE_CS, 0x1); // CHANGED 260813
	waiting(100);

    /* --- 3. Linear scan, tracking running max --------------------- */
    max_cnt = 0u;
    max_idx = 0u;

    /* Scan packed histogram words, excluding the even bin before the first bin. */
    for (i = HIST_SCAN_FIRST_BIN / 2u; i <= HIST_SCAN_LAST_BIN / 2u; i++) {
        data   = bp_read(0x2000u + i);
        data_a = 0xffffu &  data;
        data_b = 0xffffu & (data >> 16);

        bin_b = i * 2u;
        bin_a = i * 2u + 1u;
		

        if ((bin_b >= HIST_SCAN_FIRST_BIN) && data_b > min_cnt && data_b > max_cnt) {
            max_cnt = data_b;
			max_idx = bin_b; // ADD 260813
			/*
            if      (offset_adc == 0xa) max_idx = bin_b + j;
            else if (offset_adc == 0xd) max_idx = (bin_b >= j) ? (bin_b - j) : 0u;
            else                        max_idx = bin_b;
			*/ // COMMENTED 260813
        }
        if ((bin_a <= HIST_SCAN_LAST_BIN) && data_a > min_cnt && data_a > max_cnt) {
            max_cnt = data_a;
			max_idx = bin_a; // ADD 260813
			
			/*
            if      (offset_adc == 0xa) max_idx = bin_a + j;
            else if (offset_adc == 0xd) max_idx = (bin_a >= j) ? (bin_a - j) : 0u;
            else                        max_idx = bin_a;
			*/  // COMMENTED 260813
        }
    }

    

    /* --- 4. Emit result ------------------------------------------- */
    if (max_cnt == 0u)
    {
        rsPutnPort0("\n\rTD:0, TDC:0\n"); // CHANGED 260813
    }
    else
    {
    	sprintf(out_str, "\n\rTD:%u, TDC:%x\n", max_idx, max_cnt); // CHANGED 260813
        rsPutnPort0(out_str);
    }
    // displayPROMPT(); // COMMENTED 260813
	waiting(100);

    /* --- 3.5 Power off RXM and TXM measurement is complete ------ */
    //power_off_rxm_txm();
}


/* ---------------------------------------------------------------------
 *  power_off_rxm_txm()   [INTERNAL no dispatcher entry, no main.H decl]
 *  Powers off both RXM (RU 3.3 V + 5 V) and TXM (5 V) rails by writing
 *  PWR_SAVE_CS = 0x1. The FPGA core stays powered. The rails are NOT
 *  restored on return caller (or th
 *
 *  e next STT / PWR command) must
 *  power them back up explicitly.
 *  Emits two ASCII status lines on UART0 before the rail drop.
 * ------------------------------------------------------------------- */
void power_off_rxm_txm(void)
{
    rsPutnPort0("\n\r RXM OFF");
    rsPutnPort0("\n\r TXM OFF");
    bp_write(PWR_SAVE_CS, 0x1);
    waiting(1000);   /* let rails settle; matches sw_shutdown() pattern */
}

void rcnt_mask(void)
{	
	bp_write(INTV_80M_MASK_CS, 0x1) ; 	
	waiting(1000);	
}
void rcnt_mask_clr(void)
{	
	bp_write(INTV_80M_MASK_CS, 0x0) ; 	
	waiting(1000);	
}


void rcv_offset(void)
{
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r Offset Setting!") ;

	if (debug_st.argc > 3)
	{
		rsPutnPort0("\n\r Invalid argument... over 3 char") ;
	} else
	{
		if (str_cmp(debug_st.argv[1], "+") == 0) bp_write(OFFSET_ADC_CS, 0xa) ; 
		else if (str_cmp(debug_st.argv[1], "-") == 0) bp_write(OFFSET_ADC_CS, 0xd) ; 
		bp_write(OFFSET_CNT_CS, str2hex(debug_st.argv[2])) ; 
	}
	
}

void rcv_threshold(void)
{
	unsigned int	data;

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r threshold 2bit write !") ;

	if (debug_st.argc > 2)
	{
		rsPutnPort0("\n\r Invalid argument... over 1 char") ;
	} else
	{
		data = 0x1f & str32hex(debug_st.argv[1]) ;		
		bp_write(RCV_TRSD_CS, data) ;
	}
}

void reg_read(void)
{
	unsigned int	addr;
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r reg read test!") ;

	if (debug_st.argc > 3)
	{
		rsPutnPort0("\n\r Invalid argument... over 2 char") ;
	} else
	{
		addr = str32hex(debug_st.argv[1]) ;
		data = bp_read(addr) ;
		sprintf(out_str, "\n\r%04X, %08X", addr, data) ;
		rsPutnPort0(out_str) ;
	}		
}

void reg_write(void)
{
	unsigned int	addr;
	unsigned int	data;

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r reg write test!") ;

	if (debug_st.argc > 4)
	{
		rsPutnPort0("\n\r Invalid argument... over 3 char") ;
	} else
	{
		addr = str32hex(debug_st.argv[1]) ;
		data = str32hex(debug_st.argv[2]) ;
		bp_write(addr, data) ;
	}
}

void power_save(void)
{
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];
	
	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
	data = str32hex(debug_st.argv[1]) ;
		
	if (data == 0x0)
	{
		bp_write(PWR_SAVE_CS, data);	
//		rsPutnPort0("\n\r Power Save Stop!") ;
	}
	else
	{
		bp_write(PWR_SAVE_CS, data);
		data = bp_read(PWR_SAVE_CS) ;
//		sprintf(out_str, "\n\rPWR setting, %08X", data) ;	
//		rsPutnPort0(out_str) ;
	}
}

// before dac void spi_read(void)
// before dac {
// before dac 	unsigned int	addr;
// before dac 	unsigned int	data;
// before dac 	unsigned char	out_str[MAX_DBGSTR];
// before dac     rsPutnPort0("\n\r spi read !") ;
// before dac 
// before dac 	if (debug_st.argc > 2)
// before dac 	{
// before dac 		rsPutnPort0("\n\r Invalid argument... over 1 char") ;
// before dac 	} else
// before dac 	{
// before dac 		addr = 0x0f0000 & ( str32hex(debug_st.argv[1]) << 16) ;
// before dac 		data = addr | 0x800000;	
// before dac 		bp_write(SPI_CMD_REG_CS, data) ;
// before dac 		waiting(1000);
// before dac 		data = 0xffff & bp_read(SPI_RD_BUF_CS) ;
// before dac 		sprintf(out_str, "\n\rSPI Read, %04X", data) ;
// before dac 		rsPutnPort0(out_str) ;
// before dac 	}	
// before dac }

// new dac AD9717
void spi_read(void)
{
	unsigned int	addr;
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];
//    rsPutnPort0("\n\r spi read !") ;

	if (debug_st.argc > 2)
	{
		rsPutnPort0("\n\r Invalid argument... over 1 char") ;
	} else
	{
		addr = 0x7f00 & ( str32hex(debug_st.argv[1]) << 8) ;
		data = addr | 0x8000;	
		bp_write(SPI_CMD_REG_CS, data) ;
		waiting(1000);
		data = 0xff & bp_read(SPI_RD_BUF_CS) ;
		sprintf(out_str, "\n\rSPI Read, %04X", data) ;
		rsPutnPort0(out_str) ;
	}	
}

// before dac void spi_write(void)
// before dac {
// before dac 	unsigned int	addr;
// before dac 	unsigned int	data;
// before dac 
// before dac 	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
// before dac     rsPutnPort0("\n\r spi write !") ;
// before dac 
// before dac 	if (debug_st.argc > 3)
// before dac 	{
// before dac 		rsPutnPort0("\n\r Invalid argument... over 2 char") ;
// before dac 	} else
// before dac 	{
// before dac 		addr = 0x0f0000 & ( str32hex(debug_st.argv[1]) << 16) ;		
// before dac 		data = addr | (0xffff & str32hex(debug_st.argv[2]));		
// before dac 		bp_write(SPI_CMD_REG_CS, data) ;
// before dac 	}
// before dac }

// new dac AD9717
void spi_write(void)
{
	unsigned int	addr;
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
    rsPutnPort0("\n\r spi write !") ;

	if (debug_st.argc > 3)
	{
		rsPutnPort0("\n\r Invalid argument... over 2 char") ;
	} else
	{
		addr = 0x7f00 & ( str32hex(debug_st.argv[1]) << 8) ;		
		data = addr | (0xff & str32hex(debug_st.argv[2]));		
		bp_write(SPI_CMD_REG_CS, data) ;
	}
}

static int parse_hex_word(const unsigned char *text, unsigned int max_digits,
                          unsigned int *value)
{
    unsigned int count = 0u, result = 0u, digit;
    if (text[0] == '0' && (text[1] == 'X' || text[1] == 'x')) text += 2;
    for (; *text != '\0'; ++text) {
        if (++count > max_digits) return 0;
        if (*text >= '0' && *text <= '9') digit = *text - '0';
        else if (*text >= 'A' && *text <= 'F') digit = *text - 'A' + 10u;
        else if (*text >= 'a' && *text <= 'f') digit = *text - 'a' + 10u;
        else return 0;
        result = (result << 4) | digit;
    }
    if (count == 0u) return 0;
    *value = result;
    return 1;
}

void ad_spi_write(void)
{
    unsigned int word;
    if (!parse_hex_word(debug_st.argv[1], 6u, &word)) {
        rsPutnPort0("\n\rASPW ARG ERR\n");
        return;
    }
    bp_write(AD_SPI_CMD_REG_CS, word);
}

void spi_reset(void)
{	
	bp_write(SPI_DAC_RST, 0x0) ; 	
	waiting(1000);	
}


/* ---------------------------------------------------------------------
 *  txm_init(void)
 *  Assign 1Hz single mode as default if Hz mode not selected
 * ------------------------------------------------------------------- */
void txm_init(void)
{
	alt_u8	i = 0;

	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];	
	unsigned int uart_rd;

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;

	if (debug_st.argc > 3)
	{
		rsPutnPort0("\n\r Invalid argument... over 2 char") ;
	} else
		
	{	
//0514		bp_write(PWR_SAVE_CS, 0x0111);			
//0514
//0514// Excelitas V1.1
//0514		bp_write(SPI_CMD_REG_CS, 0x20000) ;		
//0514		waiting(1000);
//0514		bp_write(SPI_CMD_REG_CS, 0x30100) ;		
//0514		waiting(1000);
//0514		bp_write(SPI_CMD_REG_CS, 0x401FF) ;		
//0514		waiting(1000);
//0514		bp_write(SPI_CMD_REG_CS, 0x864C1) ;		
//0514		waiting(1000);
//0514		bp_write(SPI_CMD_REG_CS, 0x90000) ;		
//0514		waiting(1000);
//0514		bp_write(SPI_CMD_REG_CS, 0xA1EB9) ;	
//0514		waiting(1000);
//0514		bp_write(SPI_CMD_REG_CS, 0xB199A) ;		
//0514		waiting(1000);

//0531 valu //org		bp_write(SPI_CMD_REG_CS, 0x95DB2) ;		
//0531 valu 		bp_write(SPI_CMD_REG_CS, 0x951EC) ;		
//0531 valu 		waiting(1000);
//0531 valu //org		bp_write(SPI_CMD_REG_CS, 0xA0290) ;		
//0531 valu 		bp_write(SPI_CMD_REG_CS, 0xA0F5D) ;	
//0531 valu 		waiting(1000);
//0531 valu 		bp_write(SPI_CMD_REG_CS, 0xB199A) ;		
//0531 valu 		waiting(1000);


		//pdown		
//0514		bp_write(PDOWN_CS, 0x1) ;	
//0514		waiting(1000);
		
//0615		bp_write(PWR_SAVE_CS, 0x1111);
//0615		waiting(100); // add 260402
		
		
		for (i = 0; i < 1023; i++)
		{
			uart_rd = bp_read(TXM_UART_ST_CS) ;
			if (uart_rd == 0x79)
			{
				
				waiting(5100); // 5000 nok, 5010 ok h20FE2B = d2,162,219 x 6.667 nsec = 14,415,514 nsec = 14.416 msec
				
				rsPutcPort1(0xAA);
				rsPutcPort1(0xDD);
				//   0xAA, 0xDD  
				// Command : 2 bytes 
				//   0x10, 0x01(*)
				rsPutcPort1(0x10);
				rsPutcPort1(0x01); // hz config
				// data : 3 bytes 
				//   A(*), B(*)    , C(0x00) 
				//   (A : 0x00-1Hz / 0x01-3Hz / 0x02-5Hz /0x03-10Hz)
				//        (B : 0x00-single / 0x01 continue) 
				// rsPutcPort1(0xa1); // A
				rsPutcPort1(0x1a); // A 1 Hz
				rsPutcPort1(0x0); // B
				rsPutcPort1(0x00); // C
				// inner code
				//   0x00, 0x01, 0x30 
				rsPutcPort1(0x00);
				rsPutcPort1(0x01);
				rsPutcPort1(0x30);
				// end		
				//   0xBB, 0xCC 
				rsPutcPort1(0xBB);
				rsPutcPort1(0xCC);
				
				bp_write(HZ_TYPE_CS, 0x1a) ; // A : 0x00-1Hz		
		
				break ;
			}
		}		
		//rsPutnPort0("\n\r Init_OK") ;
	}	
}


void sw_shutdown(void)
{	
	bp_write(SW_ST_DOWN_CS, 0x0) ; 	
	waiting(1000);	
}

void sw_shutdown_clr(void)
{	
	bp_write(SW_ST_DOWN_CS, 0x1) ; 	
	waiting(1000);	
}

//BME688 void temp_read(void)
//BME688 {
//BME688 	unsigned int	addr;
//BME688 	unsigned int	data;
//BME688 	unsigned int	tmp_raw_h, tmp_raw_m, tmp_raw_l;
//BME688 	unsigned int	temp_adc;
//BME688 	
//BME688 	unsigned int	par_t1_h, par_t1_l, par_t1;
//BME688 	unsigned int	par_t2_h, par_t2_l, par_t2;
//BME688 	unsigned int	par_t3;
//BME688 
//BME688 	unsigned int	var1, var2, var3, sum, temp_val;
//BME688 	
//BME688 	unsigned char	out_str[MAX_DBGSTR];
//BME688 
//BME688 	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//BME688 //    rsPutnPort0("\n\r temp read !") ;
//BME688 
//BME688 	if (debug_st.argc > 2)
//BME688 	{
//BME688 		rsPutnPort0("\n\r Invalid argument... over 1 char") ;
//BME688 	} else
//BME688 	{
//BME688 		addr = 0x7f00 & (0x73 << 8) ;		
//BME688 		data = addr | 0x10;		
//BME688 		bp_write(TSPI_CMD_REG_CS, data) ;
//BME688 		waiting(5000);	
//BME688 		
//BME688 		addr = 0x7400;		
//BME688 		data = addr | 0x21;		
//BME688 		bp_write(TSPI_CMD_REG_CS, data) ;
//BME688 		waiting(5000);	
//BME688 		
//BME688 		addr = 0x2200 ;
//BME688 		data = addr | 0x8000;	
//BME688 		bp_write(TSPI_CMD_REG_CS, data) ;
//BME688 		waiting(5000);
//BME688 		tmp_raw_h = 0xff & bp_read(TSPI_RD_BUF_CS) ;
//BME688 		addr = 0x2300 ;
//BME688 		data = addr | 0x8000;	
//BME688 		bp_write(TSPI_CMD_REG_CS, data) ;
//BME688 		waiting(5000);
//BME688 		tmp_raw_m = 0xff & bp_read(TSPI_RD_BUF_CS) ;
//BME688 		addr = 0x2400 ;
//BME688 		data = addr | 0x8000;	
//BME688 		bp_write(TSPI_CMD_REG_CS, data) ;
//BME688 		waiting(5000);
//BME688 		tmp_raw_l = 0xf0 & bp_read(TSPI_RD_BUF_CS) ;
//BME688 		
//BME688 		addr = 0x7f00 & (0x73 << 8) ;		
//BME688 		data = addr | 0x00;		
//BME688 		bp_write(TSPI_CMD_REG_CS, data) ;
//BME688 		waiting(5000);			
//BME688 
//BME688 		bp_write(TSPI_CMD_REG_CS, 0xEA00) ; //address 0xEA
//BME688 		waiting(5000);
//BME688 		par_t1_h = 0xff00 & (bp_read(TSPI_RD_BUF_CS)<<8) ;
//BME688 		bp_write(TSPI_CMD_REG_CS, 0xE900) ; //address 0xE9
//BME688 		waiting(5000);
//BME688 		par_t1_l = 0xff & bp_read(TSPI_RD_BUF_CS) ;
//BME688 		par_t1 = par_t1_h | par_t1_l;
//BME688 
//BME688 		bp_write(TSPI_CMD_REG_CS, 0x8B00) ; //address 0x8B
//BME688 		waiting(5000);
//BME688 		par_t2_h = 0xff00 & (bp_read(TSPI_RD_BUF_CS)<<8) ;
//BME688 		bp_write(TSPI_CMD_REG_CS, 0x8A00) ; //address 0x8A
//BME688 		waiting(5000);
//BME688 		par_t2_l = 0xff & bp_read(TSPI_RD_BUF_CS) ;
//BME688 		par_t2 = par_t2_h | par_t2_l;
//BME688 
//BME688 		bp_write(TSPI_CMD_REG_CS, 0x8C00) ; //address 0x8C
//BME688 		waiting(5000);
//BME688 		par_t3 = 0xff & bp_read(TSPI_RD_BUF_CS) ;
//BME688 		
//BME688 		temp_adc = (0xff000 & (tmp_raw_h << 12)) | (0xff0 & (tmp_raw_m << 4)) | (0xf & (tmp_raw_l >> 4));
//BME688 
//BME688 		var1 = (temp_adc >> 3) - (par_t1 << 1);
//BME688 		var2 = (var1 * par_t2) >> 11;
//BME688 		var3 = ((var1 >> 1) * (var1 >> 1)) >> 12;
//BME688 		var3 = (var3 * (par_t3 << 4)) >> 14;
//BME688 		sum = var2 + var3;
//BME688 		temp_val = (sum*5 + 0x80)>>8;
//BME688 		
//BME688 		sprintf(out_str, "\n\rTXM_temp_dec, %d", temp_val) ;
//BME688 		rsPutnPort0(out_str) ;		
//BME688 	}
//BME688 }

//BME280
/* 
BME280_S32_t t_fine;
BME280_S32_t BME280_compensate_T_int32(BME280_S32_t adc_T)
{
BME280_S32_t var1, var2, T;
var1 = ((((adc_T>>3) – ((BME280_S32_t)dig_T1<<1))) * ((BME280_S32_t)dig_T2)) >> 11;
var2 = (((((adc_T>>4) – ((BME280_S32_t)dig_T1)) * ((adc_T>>4) – ((BME280_S32_t)dig_T1))) >> 12) * ((BME280_S32_t)dig_T3)) >> 14; 
t_fine = var1 + var2;
T = (t_fine * 5 + 128) >> 8;
return T;
}
*/

void test_define(void)
{
	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
    
	if (str_cmp(debug_st.argv[1], "1") == 0)	{
		bp_write(SIG_TEST_DFF_CS, 0x1);
//		rsPutnPort0("\n\r self test yes!") ;
	}
	else if (str_cmp(debug_st.argv[1], "0") == 0)	{
		bp_write(SIG_TEST_DFF_CS, 0x0);
//		rsPutnPort0("\n\r self test no !") ;
	}	
}

void trst_write(void)
{
	unsigned int	data;

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r i txm reset write !") ;

	data = 0x1 & str32hex(debug_st.argv[1]) ;		
	bp_write(TRESET_CS, data) ;
}
			
/* 261210 stage 2: poll F_READY every 100 us for at most
 * F_READY_TIMEOUT_US. Returns 1 as soon as it reads high, 0 on timeout. */
#define F_READY_TIMEOUT_US 50000u
static int wait_f_ready(void)
{
    unsigned int t;
    for (t = 0u; t < F_READY_TIMEOUT_US; t += 100u) {
        if (f_ready()) return 1;
        usleep(100);
    }
    return f_ready();
}

static int accumulate(void)
{
    alt_u32 started;
    /* 261210 stage 2: TXM configured (packet + HZ_TYPE) -> F_READY high
     * -> TEST_START (F_SHOT_TRG_IN), accumulation starts. TEST_START is
     * written only here, so LAS and STT are both gated. No F_READY within
     * the timeout: rails off, RDY ERR, no shot. The rails check is in
     * test_start() (STT); LAS switches the rails on itself. */
    if (!wait_f_ready()) {
        bp_write(PWR_SAVE_CS, 1u);
        rsPutnPort0("\n\rRDY ERR\n");
        return 0;
    }
    IOWR_ALTERA_AVALON_TIMER_CONTROL(TIMESTAMP_TIMER_BASE, ALTERA_AVALON_TIMER_CONTROL_STOP_MSK);
    IOWR_ALTERA_AVALON_TIMER_PERIODL(TIMESTAMP_TIMER_BASE, 0xFFFFu);
    IOWR_ALTERA_AVALON_TIMER_PERIODH(TIMESTAMP_TIMER_BASE, 0xFFFFu);
    IOWR_ALTERA_AVALON_TIMER_CONTROL(TIMESTAMP_TIMER_BASE,
        ALTERA_AVALON_TIMER_CONTROL_CONT_MSK | ALTERA_AVALON_TIMER_CONTROL_START_MSK);
    las_rdy_seen = 0u;
    bp_write(TEST_START_CS, 1u);
    started = accumulation_timer_snap();
    for (;;) {
        las_rdy_seen |= f_ready();            /* 261210 debug */
        if (bp_read(TOTAL_TEST_END_CS) == 1u) return 1;
        if ((alt_u32)(started - accumulation_timer_snap()) >= 1000000000u) break;
        usleep(100);
    }
    bp_write(PWR_SAVE_CS, 1u);
    rsPutnPort0("\n\rAccum ERR\n");
    return 0;
}

void test_start(void)
{
    /* 261210: STT can be typed with the rails off; LAS cannot. */
    if (bp_read(PWR_SAVE_CS) != 0x1111u) {
        rsPutnPort0("\n\rPWR ERR\n");
        return;
    }
    (void)accumulate();
}

void tspi_read(void)
{
	unsigned int	addr;
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];
//    rsPutnPort0("\n\r t spi read !") ;

	if (debug_st.argc > 2)
	{
		rsPutnPort0("\n\r Invalid argument... over 1 char") ;
	}
	else
	{
		addr = 0x7f00 & ( str32hex(debug_st.argv[1]) << 8) ;
		data = addr | 0x8000;	
		bp_write(TSPI_CMD_REG_CS, data) ;
		waiting(1000);
		data = 0xff & bp_read(TSPI_RD_BUF_CS) ;
		sprintf(out_str, "\n\rT SPI Read, %02X", data) ;
		rsPutnPort0(out_str) ;
	}	
}

void tspi_write(void)
{
	unsigned int	addr;
	unsigned int	data;

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r temp spi write !") ;

	if (debug_st.argc > 3)
	{
		rsPutnPort0("\n\r Invalid argument... over 2 char") ;
	} else
	{
		addr = 0x7f00 & ( str32hex(debug_st.argv[1]) << 8) ;		
		data = addr | (0xff & str32hex(debug_st.argv[2]));		
		bp_write(TSPI_CMD_REG_CS, data) ;
	}
}

void txm_align_uart1(void)
{
	unsigned int	a_data;
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r TXM Align Setting!") ;

	if (debug_st.argc > 3)
	{
		rsPutnPort0("\n\r Invalid argument... over 2 char") ;
	} else
	{
		a_data = str32hex(debug_st.argv[1]) ;
		
		rsPutcPort1(0xAA);
		rsPutcPort1(0xDD);
		//   0xAA, 0xDD  
		// Command : 2 bytes 
		//   0x10, 0x03(*)
		rsPutcPort1(0x10);
		rsPutcPort1(0x03); // align config
		// data : 3 bytes 
		//   A(*), B(0x00), C(0x00) 
		//   (A : 0x00-Low / 0x01-Medium / 0x02-High)
		rsPutcPort1(a_data);
		rsPutcPort1(0x00);
		rsPutcPort1(0x00);
		// inner code
		//   0x00, 0x01, 0x30 
		rsPutcPort1(0x00);
		rsPutcPort1(0x01);
		rsPutcPort1(0x30);
		// end		
		//   0xBB, 0xCC 
		rsPutcPort1(0xBB);
		rsPutcPort1(0xCC);
		
		sprintf(out_str, "\n\rTXM Algin : 0-l, 1-m, 2-h, %01X" , a_data) ;
		rsPutnPort0(out_str) ;
	}	
}

void txm_beam_uart1(void)
{
	unsigned int	a_data;
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r TXM Beam Setting!") ;

	if (debug_st.argc > 3)
	{
		rsPutnPort0("\n\r Invalid argument... over 2 char") ;
	} else
	{
		a_data = str32hex(debug_st.argv[1]) ;
		
		rsPutcPort1(0xAA);
		rsPutcPort1(0xDD);
		//   0xAA, 0xDD  
		// Command : 2 bytes 
		//   0x10, 0x02(*)
		rsPutcPort1(0x10);
		rsPutcPort1(0x02); // beam config
		// data : 3 bytes 
		//   A(*), B(0x00), C(0x00) 
		//   (A : 0x00-Beam off / 0x01-Beam on)
		rsPutcPort1(a_data);
		rsPutcPort1(0x00);
		rsPutcPort1(0x00);
		// inner code
		//   0x00, 0x01, 0x30 
		rsPutcPort1(0x00);
		rsPutcPort1(0x01);
		rsPutcPort1(0x30);
		// end		
		//   0xBB, 0xCC 
		rsPutcPort1(0xBB);
		rsPutcPort1(0xCC);
		
		sprintf(out_str, "\n\rTXM Beam : 0-off, 1-on, %01X" , a_data) ;
		rsPutnPort0(out_str) ;
	}	
}

void txm_hz_uart1(void)
{
	unsigned int	data;

	unsigned int	a_data;
	unsigned int	b_data;
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r TXM Hz Setting!") ;


	if (debug_st.argc > 4)
	{
		rsPutnPort0("\n\r Invalid argument... over 3 char") ;
	} else
	{
		a_data = str32hex(debug_st.argv[1]) ;
		b_data = str32hex(debug_st.argv[2]) ;
//		a_data = uart_if_st.argv[1] ;
//		b_data = uart_if_st.argv[2] ;
		
		rsPutcPort1(0xAA);
		rsPutcPort1(0xDD);
		//   0xAA, 0xDD  
		// Command : 2 bytes 
		//   0x10, 0x01(*)
		rsPutcPort1(0x10);
		rsPutcPort1(0x01); // hz config
		// data : 3 bytes 
		//   A(*), B(*)    , C(0x00) 
		//   (A : 0x00-1Hz / 0x01-3Hz / 0x02-5Hz /0x03-10Hz)
		//        (B : 0x00-single / 0x01 continue) 
		rsPutcPort1(a_data);
		rsPutcPort1(b_data);
		rsPutcPort1(0x00);
		// inner code
		//   0x00, 0x01, 0x30 
		rsPutcPort1(0x00);
		rsPutcPort1(0x01);
		rsPutcPort1(0x30);
		// end		
		//   0xBB, 0xCC 
		rsPutcPort1(0xBB);
		rsPutcPort1(0xCC);
		
		if (a_data == 0x0) { // A : 0x00-1Hz
			data = (0xf00 &(b_data << 8)) | 0x1a ; 
			bp_write(HZ_TYPE_CS, data) ; 
			sprintf(out_str, "\n\rTXM Hz A = %02X , S/C B, %01X", data, b_data) ;
			rsPutnPort0(out_str) ;
			}
		else if (a_data == 0x1) { // 0x01-3Hz
			data = (0xf00 &(b_data << 8)) | 0x3a ; 
			bp_write(HZ_TYPE_CS, data) ; 
			sprintf(out_str, "\n\rTXM Hz A = %02X , S/C B, %01X", data, b_data) ;
			rsPutnPort0(out_str) ;
			}
		else if (a_data == 0x2) { // 0x02-5Hz
			data = (0xf00 &(b_data << 8)) | 0x55 ; 
			bp_write(HZ_TYPE_CS, data) ; 
			sprintf(out_str, "\n\rTXM Hz A = %02X , S/C B, %01X", data, b_data) ;
			rsPutnPort0(out_str) ;
			}
		else if (a_data == 0x3) { // 0x03-10Hz
			data = (0xf00 &(b_data << 8)) | 0xa1 ; 
			bp_write(HZ_TYPE_CS, data) ; 
			sprintf(out_str, "\n\rTXM Hz A = %02X , S/C B, %01X", data, b_data) ;
			rsPutnPort0(out_str) ;
			}	
		
	}	
}


void volt_detect(void)
{
	unsigned int	mode;
	unsigned int	ltc_temp_h, ltc_temp_l, ltc_temp;
	unsigned int	ltc_v1_h, ltc_v1_l, ltc_v1;
	unsigned int	ltc_v2_h, ltc_v2_l, ltc_v2;
	unsigned int	ltc_v3_h, ltc_v3_l, ltc_v3;
	unsigned int	ltc_v4_h, ltc_v4_l, ltc_v4;
	unsigned int	ltc_vcc_h, ltc_vcc_l, ltc_vcc;
	
	unsigned char	out_str[MAX_DBGSTR];
	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r Volt detec !") ;
	mode = str32hex(debug_st.argv[1]) ;
//	bp_write(LTC2990_WT_CS, 0x1f) ;
	bp_write(LTC2990_WT_CS, mode) ;
	waiting(1000);	
	bp_write(LTC2990_WID_CS, 0x0) ;
	waiting(1000);	
	bp_write(LTC2990_CMD_CS, 0x9801) ;
	waiting(1000);	
	bp_write(LTC2990_WID_CS, 0x1) ;
	waiting(1000);		

	bp_write(LTC2990_CMD_CS, 0x9804) ;
	waiting(1000);	
	ltc_temp_h = 0x1f & bp_read(LTC2990_RD_CS) ;
	bp_write(LTC2990_CMD_CS, 0x9805) ;
	waiting(1000);	
	ltc_temp_l = 0xff & bp_read(LTC2990_RD_CS) ;	
	ltc_temp = (0x1f00 & (ltc_temp_h<<8)) | (0xff & ltc_temp_l); // 1bit 0.0625 c
	
	bp_write(LTC2990_CMD_CS, 0x9806) ;
	waiting(1000);	
	ltc_v1_h = 0x3f & bp_read(LTC2990_RD_CS) ;
	bp_write(LTC2990_CMD_CS, 0x9807) ;
	waiting(1000);	
	ltc_v1_l = 0xff & bp_read(LTC2990_RD_CS) ;	
	ltc_v1 = (0x3f00 & (ltc_v1_h<<8)) | (0xff & ltc_v1_l); // 1bit 305.18µV
	
	bp_write(LTC2990_CMD_CS, 0x9808) ;
	waiting(1000);	
	ltc_v2_h = 0x3f & bp_read(LTC2990_RD_CS) ;
	bp_write(LTC2990_CMD_CS, 0x9809) ;
	waiting(1000);	
	ltc_v2_l = 0xff & bp_read(LTC2990_RD_CS) ;	
	ltc_v2 = (0x3f00 & (ltc_v2_h<<8)) | (0xff & ltc_v2_l);
	
	bp_write(LTC2990_CMD_CS, 0x980a) ;
	waiting(1000);	
	ltc_v3_h = 0x3f & bp_read(LTC2990_RD_CS) ;
	bp_write(LTC2990_CMD_CS, 0x980b) ;
	waiting(1000);	
	ltc_v3_l = 0xff & bp_read(LTC2990_RD_CS) ;	
	ltc_v3 = (0x3f00 & (ltc_v3_h<<8)) | (0xff & ltc_v3_l);
	
	bp_write(LTC2990_CMD_CS, 0x980c) ;
	waiting(1000);	
	ltc_v4_h = 0x3f & bp_read(LTC2990_RD_CS) ;
	bp_write(LTC2990_CMD_CS, 0x980d) ;
	waiting(1000);	
	ltc_v4_l = 0xff & bp_read(LTC2990_RD_CS) ;	
	ltc_v4 = (0x3f00 & (ltc_v4_h<<8)) | (0xff & ltc_v4_l);	

	bp_write(LTC2990_CMD_CS, 0x980e) ;
	waiting(1000);	
	ltc_vcc_h = 0x3f & bp_read(LTC2990_RD_CS) ;
	bp_write(LTC2990_CMD_CS, 0x980f) ;
	waiting(1000);	
	ltc_vcc_l = 0xff & bp_read(LTC2990_RD_CS) ;	
	ltc_vcc = (0x3f00 & (ltc_vcc_h<<8)) | (0xff & ltc_vcc_l);	
	
	sprintf(out_str, "\n\r Temp, %04x", ltc_temp) ;
	rsPutnPort0(out_str) ;		
	sprintf(out_str, "\n\r V1, %04x", ltc_v1) ;
	rsPutnPort0(out_str) ;		
	sprintf(out_str, "\n\r V2, %04x", ltc_v2) ;
	rsPutnPort0(out_str) ;		
	sprintf(out_str, "\n\r V3, %04x", ltc_v3) ;
	rsPutnPort0(out_str) ;		
	sprintf(out_str, "\n\r V4, %04x", ltc_v4) ;
	rsPutnPort0(out_str) ;		
	sprintf(out_str, "\n\r VCC, %04x", ltc_vcc) ;
	rsPutnPort0(out_str) ;	
}














void host_power_save(void)
{
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];
	
	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
	data = str32hex(debug_st.argv[2]) ;
		
	if (data == 0x0)	{ // power off
//imsi block		bp_write(PWR_SAVE_CS, data);
		bp_write(PWR_SAVE_CS, 0x1);
	}
	else if (data == 0x1){ // power standby
		bp_write(PWR_SAVE_CS, 0x1);
	}
	else if (data == 0x2){ // power normal
		rails_on();                        // 261209: + 5 ms
	}
}



void host_txm_hz_uart1(void)
{
	unsigned int	data;

	unsigned int	mode;
	unsigned int	a_data;
	unsigned int	b_data;
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;

//	a_data = uart_if_st.argv[1] ;
//	b_data = uart_if_st.argv[2] ;
	mode = str32hex(debug_st.argv[2]) ;
	if (mode == 0x0) { a_data = 0x0; b_data = 0x0; }
	else if (mode == 0x1) { a_data = 0x1; b_data = 0x0; }
	else if (mode == 0x2) { a_data = 0x2; b_data = 0x0; }
	else if (mode == 0x3) { a_data = 0x3; b_data = 0x0; }
	else if (mode == 0x4) { a_data = 0x0; b_data = 0x1; }
	else if (mode == 0x5) { a_data = 0x1; b_data = 0x1; }
	else if (mode == 0x6) { a_data = 0x2; b_data = 0x1; }
	else if (mode == 0x7) { a_data = 0x3; b_data = 0x1; }
	else if (mode == 0x8) { a_data = 0x0; b_data = 0x0; }
	
	rsPutcPort1(0xAA);
	rsPutcPort1(0xDD);
	//   0xAA, 0xDD  
	// Command : 2 bytes 
	//   0x10, 0x01(*)
	rsPutcPort1(0x10);
	rsPutcPort1(0x01); // hz config
	// data : 3 bytes 
	//   A(*), B(*)    , C(0x00) 
	//   (A : 0x00-1Hz / 0x01-3Hz / 0x02-5Hz /0x03-10Hz)
	//        (B : 0x00-single / 0x01 continue) 
	rsPutcPort1(a_data);
	rsPutcPort1(b_data);
	rsPutcPort1(0x00);
	// inner code
	//   0x00, 0x01, 0x30 
	rsPutcPort1(0x00);
	rsPutcPort1(0x01);
	rsPutcPort1(0x30);
	// end		
	//   0xBB, 0xCC 
	rsPutcPort1(0xBB);
	rsPutcPort1(0xCC);
	
	if (a_data == 0x0) { // A : 0x00-1Hz
		data = (0xf00 &(b_data << 8)) | 0x1a ; 
		bp_write(HZ_TYPE_CS, data) ; 
		}
	else if (a_data == 0x1) { // 0x01-3Hz
		data = (0xf00 &(b_data << 8)) | 0x3a ; 
		bp_write(HZ_TYPE_CS, data) ; 
		}
	else if (a_data == 0x2) { // 0x02-5Hz
		data = (0xf00 &(b_data << 8)) | 0x55 ; 
		bp_write(HZ_TYPE_CS, data) ; 
		}
	else if (a_data == 0x3) { // 0x03-10Hz
		data = (0xf00 &(b_data << 8)) | 0xa1 ; 
		bp_write(HZ_TYPE_CS, data) ; 
		}		
		
	if (mode == 0x8) bp_write(HZ_STOP_CS, 0x1) ; 
}


void host_txm_beam_uart1(void)
{
	unsigned int	a_data;
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;

	a_data = str32hex(debug_st.argv[2]) ;
	
	rsPutcPort1(0xAA);
	rsPutcPort1(0xDD);
	//   0xAA, 0xDD  
	// Command : 2 bytes 
	//   0x10, 0x02(*)
	rsPutcPort1(0x10);
	rsPutcPort1(0x02); // beam config
	// data : 3 bytes 
	//   A(*), B(0x00), C(0x00) 
	//   (A : 0x00-Beam off / 0x01-Beam on)
	rsPutcPort1(a_data);
	rsPutcPort1(0x00);
	rsPutcPort1(0x00);
	// inner code
	//   0x00, 0x01, 0x30 
	rsPutcPort1(0x00);
	rsPutcPort1(0x01);
	rsPutcPort1(0x30);
	// end		
	//   0xBB, 0xCC 
	rsPutcPort1(0xBB);
	rsPutcPort1(0xCC);		
}

void host_cmd(void)
{
	unsigned int	data;
	unsigned char	out_str[MAX_DBGSTR];

	DEBUG_CONTEXT *pDbg = (DEBUG_CONTEXT *)&debug_st;
//    rsPutnPort0("\n\r host cmd!") ;

	if (debug_st.argc > 4)
	{
		rsPutnPort0("\n\r Invalid argument... over 3 char") ;
	} else
	{
//		data = debug_st.argv[1] ;
//		sprintf(out_str, "\n\r par 1 = %s", data) ;	
//		rsPutnPort0(out_str);
//		
//		data = debug_st.argv[2] ;
//		sprintf(out_str, "\n\r par 2 = %s \n", data) ;	
//		rsPutnPort0(out_str);
//		waiting(10000);
		
		if (str_cmp(debug_st.argv[2], "0*E0") == 0) {
			bp_write(PWR_SAVE_CS, 0x1) ;
			rsPutcPort0(0x0D);	// imsi add 
			// >AC*84<0D> : 0x3E 0x41 0x43 0x2A 0x38 0x34 0x0D
			rsPutcPort0(0x3E);
			rsPutcPort0(0x41);
			rsPutcPort0(0x43);
			rsPutcPort0(0x2A);
			rsPutcPort0(0x38);
			rsPutcPort0(0x34);
			rsPutcPort0(0x0D);		
			//data = 0x3E41432A38340D ;
			//sprintf(out_str, "\n\r st test = %s \n", data) ;	
			//rsPutnPort0(out_str);
			waiting(10000);
			// < : 0x3C
			rsPutcPort0(0x3C);
			rsPutcPort0(0x0D); // imsi add
			
//			data = debug_st.argv[2] ;
//			sprintf(out_str, "\n\r par 2 = %s \n", data) ;	
//			rsPutnPort0(out_str);
			waiting(10000);
			
		}
		else if (str_cmp(debug_st.argv[2], "2*E2") == 0) {
			rails_on();                    // 261209: + 5 ms
			rsPutcPort0(0x0D);	 // imsi add
			// >AC*84<0D> : 0x3E 0x41 0x43 0x2A 0x38 0x34 0x0D
			rsPutcPort0(0x3E);
			rsPutcPort0(0x41);
			rsPutcPort0(0x43);
			rsPutcPort0(0x2A);
			rsPutcPort0(0x38);
			rsPutcPort0(0x34);
			rsPutcPort0(0x0D);	
			//data = 0x3E41432A38340D ;
			//sprintf(out_str, "\n\r st test = %s \n", data) ;	
			//rsPutnPort0(out_str);
			waiting(10000);
			// < : 0x3C
			rsPutcPort0(0x0D);	
			rsPutcPort0(0x3C);
			rsPutcPort0(0x0D); // imsi add
			
//			data = debug_st.argv[2] ;
//			sprintf(out_str, "\n\r par 2 = %s \n", data) ;	
//			rsPutnPort0(out_str);
			waiting(10000);
		}
	}
}	

/* =====================================================================
 *  LRF 6019 host protocol (manual chapter 6), frames >LM,<id>[,<p>]*CS<CR>
 *
 *  Frames are routed here when the line starts with '>' (debug_isr keeps
 *  them unchanged: no echo, no upper-casing). Console commands still work.
 *
 *  Reply rules (manual 6.2):
 *    valid command        >AC*84<CR>, response frame (if any), '<'
 *    execution failed     >AC*84<CR>, '!'
 *    checksum error       >NA,0*CS<CR>, '!'
 *    not supported / not allowed in this mode   >NA,1*CS<CR>, '!'
 *    bad parameter        >NA,2*CS<CR>, '!'
 *    not a frame          ignored (no reply)
 *  Standby: only Mf and Op run, anything else gets NA,1.
 *  After Op,0 every frame is ignored until the MCU cuts the power.
 *
 *  Supported: Mf 3|5, Op 0|1|2, Tb 1|2, Iv 1, Pd (custom), and the
 *  existing TXM pass-through Mt 0..8 and Rp 0|1 (behaviour unchanged).
 * ===================================================================== */
static void lrf_put(const char *s)
{
    rsPutnPort0((alt_u8 *)s);
}

static void lrf_send_frame(const char *body)
{
    char out[300];
    const unsigned char *p = (const unsigned char *)body;
    unsigned char sum = 0u;

    while (*p) sum = (unsigned char)(sum + *p++);
    sprintf(out, ">%s*%02X\r", body, (unsigned int)sum);
    lrf_put(out);
}

static void lrf_ack(void)    { lrf_put(">AC*84\r"); }
static void lrf_prompt(void) { lrf_put("<"); }
static void lrf_fail(void)   { lrf_put("!"); }

static void lrf_nack(unsigned int code)
{
    char body[8];
    sprintf(body, "NA,%u", code);
    lrf_send_frame(body);
    lrf_fail();
}

static int lrf_hex_digit(unsigned char c, unsigned int *v)
{
    if (c >= '0' && c <= '9') { *v = c - '0'; return 1; }
    if (c >= 'A' && c <= 'F') { *v = c - 'A' + 10u; return 1; }
    if (c >= 'a' && c <= 'f') { *v = c - 'a' + 10u; return 1; }
    return 0;
}

/* 0 = valid frame, 1 = not a frame (ignore), 2 = checksum error */
static int lrf_check_frame(void)
{
    const unsigned char *p = debug_st.cmdstring;
    const unsigned char *q;
    unsigned char sum = 0u;
    unsigned int hi, lo, len;

    if (p[0] != '>' || p[1] != 'L' || p[2] != 'M' || p[3] != ',') return 1;
    for (q = p + 1; *q && *q != '*' && *q != 0x0d; ++q) sum = (unsigned char)(sum + *q);
    if (*q != '*') return 1;
    if (!lrf_hex_digit(q[1], &hi) || !lrf_hex_digit(q[2], &lo) || q[3] != 0x0d) return 1;
    len = (unsigned int)(q + 4 - p);                 /* '>' .. <CR> inclusive */
    if (len < 10u || len > 16u) return 1;            /* manual: 10..16 bytes */
    return (((hi << 4) | lo) == sum) ? 0 : 2;
}

/* argv = { ">LM", id, param, CS }: one decimal digit 0..max */
static int lrf_param_digit(unsigned int max, unsigned int *v)
{
    const unsigned char *s;
    if (debug_st.argc != 4u) return 0;
    s = debug_st.argv[2];
    if (s[0] < '0' || s[0] > '9' || s[1] != '\0') return 0;
    if ((unsigned int)(s[0] - '0') > max) return 0;
    *v = (unsigned int)(s[0] - '0');
    return 1;
}

static int lrf_id(const char *id)
{
    return str_cmp(debug_st.argv[1], (unsigned char *)id) == 0;
}

/* >LM,Mf,3|5 (manual 6.5.2): fixed fake ranges, no laser. The 3-target
 * reply is the manual's own example. */
static void lrf_fake_range(unsigned int targets)
{
    if (targets == 3u) lrf_send_frame("LM,Mf,v0123400,v0432100,R000E301");
    else               lrf_send_frame("LM,Mf,v0123400,v0432100,v0532100,v0632100,R000E301");
}

/* >LM,Op,x (manual 6.1 / 6.5.6). No response frame: AC + '<'.
 *   Normal  -> Standby  Op,1    Standby -> Normal  Op,2
 *   Normal  -> Off      Op,0    (Standby -> Off by command: NA,1)
 * The reply goes out before the change so it leaves before power drops. */
static void lrf_operating_mode(unsigned int x)
{
    if (x == 0u) {
        if (opm != OPM_NORMAL) { lrf_nack(1u); return; }
        lrf_ack(); lrf_prompt();
        opm_set_off();
    }
    else if (x == 1u) { lrf_ack(); lrf_prompt(); opm_set_standby(); }
    else              { opm_set_normal(); lrf_ack(); lrf_prompt(); }
}

/* Temperature as in the manual's IBIT example: T+29.75 (two decimals). */
static void lrf_temp_text(int count16, char *out)
{
    int neg = count16 < 0;
    unsigned int a = (unsigned int)(neg ? -count16 : count16);
    unsigned int centi = (a * 625u + 50u) / 100u;    /* 1/16 C -> 1/100 C, rounded */
    sprintf(out, "T%c%u.%02u", neg ? '-' : '+', centi / 100u, centi % 100u);
}

/* >LM,Tb,1 IBIT / >LM,Tb,2 PBIT (manual 6.7.1 / 6.7.2) */
static void lrf_bit(unsigned int which)
{
    bit_result r;
    char body[48], t[12];

    lrf_ack();
    if (!bit_execute(which, &r)) { lrf_fail(); return; }    /* unknown power state */
    if (which == 1u) {
        if (!r.temp_ok) { lrf_fail(); return; }             /* no temperature: no fake value */
        lrf_temp_text(r.temp, t);
        sprintf(body, "LM,Tb,IBIT,%s,%02X", t, r.ibit);
    } else {
        sprintf(body, "LM,Tb,PBIT,%02X,%02X", r.pbit1, r.pbit2);
    }
    lrf_send_frame(body);
    lrf_prompt();
}

/* >LM,Iv,1 (manual 6.6.2): the eight fields of VSN in one frame. */
static void lrf_version(void)
{
    char body[280], field[64];
    unsigned int i;

    strcpy(body, "LM,Iv");
    for (i = 0u; i < VSN_FIELDS; ++i) {
        vsn_field(i, 1, field);
        strcat(body, ",");
        strcat(body, field);
    }
    lrf_ack();
    lrf_send_frame(body);
    lrf_prompt();
}

/* >LM,Pd (custom): TXM lasing pulse synch delay in ns. */
static void lrf_pulse_delay(void)
{
    char delay[PDL_MAX_TEXT + 1u], body[32];

    lrf_ack();
    if (pdl_read(delay) != 0u) { lrf_fail(); return; }
    sprintf(body, "LM,Pd,%s", delay);
    lrf_send_frame(body);
    lrf_prompt();
}

static void lrf_host_command(void)
{
    unsigned int x;
    int chk;

    if (opm == OPM_OFF) return;                   /* power-off pending: ignore everything */
    chk = lrf_check_frame();
    if (chk == 1) return;                         /* not a frame: ignore */
    if (chk == 2) { lrf_nack(0u); return; }       /* checksum error */

    if (opm == OPM_STANDBY && !lrf_id("Mf") && !lrf_id("Op")) {
        lrf_nack(1u);                             /* manual 6.1: Mf and Op only */
        return;
    }

    if (lrf_id("Mf")) {
        if (!lrf_param_digit(5u, &x) || (x != 3u && x != 5u)) lrf_nack(2u);
        else { lrf_ack(); lrf_fake_range(x); lrf_prompt(); }
    }
    else if (lrf_id("Op")) {
        if (!lrf_param_digit(2u, &x)) lrf_nack(2u);
        else lrf_operating_mode(x);
    }
    else if (lrf_id("Tb")) {
        if (!lrf_param_digit(2u, &x) || x == 0u) lrf_nack(2u);
        else lrf_bit(x);
    }
    else if (lrf_id("Iv")) {
        if (!lrf_param_digit(1u, &x) || x != 1u) lrf_nack(2u);
        else lrf_version();
    }
    else if (lrf_id("Pd")) {
        if (debug_st.argc != 3u) lrf_nack(2u);
        else lrf_pulse_delay();
    }
    else if (lrf_id("Mt")) {                      /* existing TXM Hz pass-through */
        if (!lrf_param_digit(8u, &x)) lrf_nack(2u);
        else { lrf_ack(); host_txm_hz_uart1(); lrf_prompt(); }
    }
    else if (lrf_id("Rp")) {                      /* existing guide-beam pass-through */
        if (!lrf_param_digit(1u, &x)) lrf_nack(2u);
        else { lrf_ack(); host_txm_beam_uart1(); lrf_prompt(); }
    }
    else lrf_nack(1u);                            /* not supported */
}
