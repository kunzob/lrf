/*------------------------------------------------------------------------------
	main.H
------------------------------------------------------------------------------*/
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <math.h>
#include <io.h>
#include <unistd.h>
#include <fcntl.h>
#include "alt_types.h"
#include "system.h"
#include "altera_avalon_timer_regs.h"
#include "altera_avalon_uart.h"
#include "altera_avalon_uart_regs.h"
#include "sys/alt_irq.h"
#include "priv/alt_legacy_irq.h"

#define ON					1
#define OFF					0
#define SET					1
#define CLEAR				0
#define	FAIL				0xffff

// nios version
#define NIOS_VER_H			0x0
#define NIOS_VER_M			0x0
#define NIOS_VER_L			0x1

// Firmware version (read by tools/build.sh for the output file name)
#define FW_VER_MAJOR 1
#define FW_VER_MINOR 0
#define FW_VER_PATCH 1

//260502 #define MAX_DBGARG			10
#define MAX_DBGARG			100
#define MAX_DBGSTR			1000 // 55


#define MAX_TXMSTR			1000 //m 14

#define H					0x48	//ASCII CODE value
#define L					0x4c	//ASCII CODE value
#define B					0x42	//ASCII CODE value
#define D					0x44	//ASCII CODE value
#define V					0x56	//ASCII CODE value

// BP REGISTER MAP

//DPRAM buffer address
#define MULT_BUF_BASE_CS	0x4000 // 0x4000 ~ 0xFFFF
#define DP_ACCU_ADD_CS		0x2000 // 0x2000 ~ 0x3FFF

// Register Access
#define CMP_DATE_CS			0x0 // FPGA Compile Date
#define BD_INFO_CS			0x1 // Board Information  
	
#define PWR_SAVE_CS			0x10 // power save
#define HZ_TYPE_CS			0x11 // Hz, Bundle Type 0xa1, 0x55, 3a, 0x1a
#define TEST_START_CS		0x12 // Test Start command 0xA5A5
#define HZ_STOP_CS  		0x13 // Test Stop 
#define ACCU_DP_CLR_CS		0x14 // Accumulate dpram clear reg
#define BND_TEST_STATUS_CS	0x15 // Test Status read only
#define SIG_TEST_STATUS_CS	0x16 // Test Status read only
#define RCV_TRG_PT			0x17 // just test configuration in lab

#define SIG_TEST_DFF_CS		0x18 // Self Test sig define
#define SIG_TEST_PST_CS		0x19 // Self Test sig position
#define SIG_TEST_PHASE_CS	0x1a // Self Test sig phase
#define TOTAL_TEST_END_CS   0x1e // Test end sig -- 261116
// interval 5msec
#define RCV_TRSD_CS			0x20 

// interval 80msec auto report
#define INTV_80M_MASK_CS	0x22 // auto report mask
#define INTV_80M_TIME_CS	0x23 // auto report data receive done

#define OFFSET_ADC_CS		0x28 
#define OFFSET_CNT_CS		0x29  
#define RANGE_ST_CS			0x2a 
#define RANGE_END_CS		0x2b 
// #define RANGE_LIST_CNT_CS	0x1a 

//--260427#define TXM_INIT_TIME_TEST_CS 0x9 
#define TXM_UART_ST_CS 		0x30
#define PDOWN_CS			0x32 // 
#define TRESET_CS			0x33 // 
#define L_LOCK_CS			0x34 // 
#define TXM_INIT_CNT_CS 	0x35 

#define AD_SPI_CMD_REG_CS	0x36  
#define SPI_CMD_REG_CS		0x38  
#define SPI_RD_BUF_CS		0x39  
#define TSPI_CMD_REG_CS		0x3a  
#define TSPI_RD_BUF_CS		0x3b  
#define IPM_ADC_CS			0x3c // ipm_adc
#define DAC_MASK_CS			0x3d // ipm_adc
#define SPI_DAC_RST			0x3f // ipm_adc

#define LTC2990_CMD_CS		0x040 // LTC2990 chip id addr, command, 16bits
#define LTC2990_RD_CS		0x042 // LTC2990 read indirect data reg
#define LTC2990_STS_CS		0x043 // LTC2990 read indirect data reg
#define LTC2990_WT_CS		0x044 // LTC2990 write indirect reg
#define LTC2990_WID_CS		0x045 // LTC2990 read/write define '1' read / '0' write

#define SW_ST_DOWN_CS		0x050 // 
#define ROM_DATA_CS		0x060 // 

#define RXM_CLK_SEL_CS		0x070 // 
#define RXM_NIOS_TRG		0x071 // 

#define BD_RESET_CS	0xDEAD // board reset

#define HIST_SCAN_MIN_CNT_DEF 0xAu
#define HIST_SCAN_FIRST_BIN 21u
#define HIST_SCAN_LAST_BIN 14999u

// Variables...
typedef struct _debug_struct_ {
	unsigned char argc;
	unsigned char *argv[MAX_DBGARG];
	unsigned char cmdline[MAX_DBGSTR];
	unsigned char cmdstring[MAX_DBGSTR];
	unsigned char startindex;
	unsigned char endindex;
	unsigned char string_cnt;
	unsigned char completed;
} DEBUG_CONTEXT;

DEBUG_CONTEXT debug_st;

alt_u8	timer_1SECcount ;
alt_u8	timer_100mcount ;
alt_u8	timer_150mcount ;

//=======================================================
//				Functions declaration
//=======================================================
// Common functions
unsigned char is_lower(unsigned char c);
alt_u16 str2hex(unsigned char *s);
char str_cmp(unsigned char *s1, unsigned char *s2);
void str_cpy(char *dest, const char *src);
unsigned char to_upper(unsigned char c);
alt_u32 str32hex(alt_u8 *s);

// main.c
void waiting(alt_u16 cnt);
void init_VALUE(void);
void init_TIMER(void);
void init_UART0(void);
void init_UART1(void);
void all_interrupt_register(void);
void set_timer_running(void);
void bp_write(alt_u32 addr, alt_u32 data);
alt_u32 bp_read(alt_u32 addr);
void timer_isr(void* context, alt_u32 id);
void debug_isr(void* context, unsigned int id);

// debug.c
void clear_U0struct(void);
void rsPutcPort0(alt_u8 ch);
void rsPutnPort0(alt_u8 *s);
void displayPROMPT(void);
void debug_HANDLER(void);

void TXM_UART1(void);

// uart1

#define MAX_CMDSTR			100
#define MAX_OUTSTR			1000

//typedef struct _uart1_struct_ {
//	alt_u8 argc;
//	alt_u8 *argv[MAX_DBGARG];
//	alt_u8 cmdline[MAX_OUTSTR];
//	alt_u8 cmdstring[MAX_OUTSTR];
//	alt_u8 str_count;
//	alt_u8 startindex;
//	alt_u8 endindex;
//	alt_u8 completed;
//	alt_u8 error;
//	alt_u16 timer_count;
//	alt_u8 timer_flag;
//} UART1_CONTEXT;
//UART1_CONTEXT uart1_st;

void initUART1(void);
void InitUart1_init(unsigned int BaudRate);
void IsrUart1();

typedef struct _uart1_struct_ {
//	unsigned char argc;
//	unsigned char *argv[MAX_TXMSTR];
//	unsigned char cmdline[MAX_TXMSTR];
	unsigned char cmdstring[MAX_TXMSTR];
//	unsigned char startindex;
//	unsigned char endindex;
	unsigned char string_cnt;
	unsigned char completed;
} UART1_CONTEXT;
UART1_CONTEXT uart1_st;

void uart1_isr(void* context, unsigned int id);
void clear_U1struct(void);
void rsPutcPort1(alt_u8 ch);
void rsPutnPort1(alt_u8 *s);

void ipm_read(void);
void pdown_write(void);
void rcv_threshold(void);
void rng_cnt_read(void);
void max_bin_read(unsigned int min_cnt); 
unsigned int scan_min_cnt_arg(void);
void cnt_read_new(void);
int bme280_read_centiC(alt_32 *temperature);
int apd_dac_code(alt_32 t_centi, unsigned int *code_out);
void lasing_start(void);
void initialize_TXM_RXM(void);
