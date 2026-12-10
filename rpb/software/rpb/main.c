#include "main.h"

int main()
{
	
	init_TIMER();
	bp_write(NIOS_UART_INIT_BF, 0x1); // 261210 boot timing LED D8
	init_UART0();
	init_UART1();
	bp_write(NIOS_UART_INIT_AF, 0x1); // 261210 boot timing LED D6
	all_interrupt_register();
	
	set_timer_running();
	init_VALUE();

	
	rsPutcPort0('>');	// 261209: '>' at boot (project spec; manual 6.2 has '<')
	apd_bias_startup();	// 261209: TXM/RXM on, 25 C APD code, IBIT + PBIT, TXM/RXM off

	while (1)
	{			
		debug_HANDLER() ;
		
	}
	return 0;
}

void waiting(alt_u16 cnt)
{
	alt_u16 i;
	unsigned char tmp;

	for (i = 0; i < cnt; i++){
		tmp++;
	}
}

void init_TIMER(void)
{
	// Timer interrupt disable and stop
	IOWR_ALTERA_AVALON_TIMER_CONTROL(TIMER_0_BASE, ALTERA_AVALON_TIMER_CONTROL_STOP_MSK);
	// clear timer status
	IOWR_ALTERA_AVALON_TIMER_STATUS(TIMER_0_BASE, 0);
}

void init_UART0(void)
{
	//	enable uart rx interrupt
	IOWR_ALTERA_AVALON_UART_CONTROL(UART_0_BASE, ALTERA_AVALON_UART_CONTROL_RRDY_MSK);
}

void init_UART1(void)
{
	//	enable uart rx interrupt
	IOWR_ALTERA_AVALON_UART_CONTROL(UART_1_BASE, ALTERA_AVALON_UART_CONTROL_RRDY_MSK);
}

void all_interrupt_register(void)
{
	// register timer interrupt
	alt_ic_isr_register(
			TIMER_0_IRQ_INTERRUPT_CONTROLLER_ID,
			TIMER_0_IRQ,
			timer_isr,
			TIMER_0_BASE,
			NULL);

	// register uart0 interrupt
	alt_ic_isr_register(
			UART_0_IRQ_INTERRUPT_CONTROLLER_ID,
			UART_0_IRQ,
			debug_isr,
			UART_0_BASE,
			NULL);
			
	// register uart1 interrupt
	alt_ic_isr_register(
			UART_1_IRQ_INTERRUPT_CONTROLLER_ID,
			UART_1_IRQ,
			uart1_isr,
			UART_1_BASE,
			NULL);			
}

void set_timer_running(void)
{
	// enable timer interrupt and run timer
	IOWR_ALTERA_AVALON_TIMER_CONTROL(TIMER_0_BASE, ALTERA_AVALON_TIMER_CONTROL_ITO_MSK
									| ALTERA_AVALON_TIMER_CONTROL_START_MSK
									| ALTERA_AVALON_TIMER_CONTROL_CONT_MSK);
}

void init_VALUE(void)
{
	timer_1SECcount = 100 ;
	timer_100mcount = 10 ;
	timer_150mcount = 15 ;
}

void bp_write(alt_u32 addr, alt_u32 data)
{
	IOWR(NP_0_BASE, addr, data);
}

alt_u32 bp_read(alt_u32 addr)
{
	alt_u32 tmp;

	tmp = IORD(NP_0_BASE, addr);
	return(tmp);
}

// Free-running 50 MHz down-counter on TIMESTAMP_TIMER; no interrupt.
// Started once from main().
// Used for us-resolution elapsed-time measurement
void usec_timer_start(void)
{
	IOWR_ALTERA_AVALON_TIMER_CONTROL(TIMESTAMP_TIMER_BASE, ALTERA_AVALON_TIMER_CONTROL_STOP_MSK);
	IOWR_ALTERA_AVALON_TIMER_PERIODL(TIMESTAMP_TIMER_BASE, 0xFFFF);
	IOWR_ALTERA_AVALON_TIMER_PERIODH(TIMESTAMP_TIMER_BASE, 0xFFFF);
	IOWR_ALTERA_AVALON_TIMER_CONTROL(TIMESTAMP_TIMER_BASE, ALTERA_AVALON_TIMER_CONTROL_CONT_MSK |  ALTERA_AVALON_TIMER_CONTROL_START_MSK);
}

// Latch and read the 32-bit counter (counts DOWN).
alt_32 usec_timer_snap(void)
{
	alt_32 lo, hi;
	IOWR_ALTERA_AVALON_TIMER_SNAPL(TIMESTAMP_TIMER_BASE, 0);
	lo = IORD_ALTERA_AVALON_TIMER_SNAPL(TIMESTAMP_TIMER_BASE) & 0XFFFF;
	hi = IORD_ALTERA_AVALON_TIMER_SNAPH(TIMESTAMP_TIMER_BASE) & 0XFFFF;
	return (hi << 16)| lo;
}

/* Real blocking delays built on the free-running TIMESTAMP_TIMER.
 * TIMESTAMP_TIMER runs at 50 MHz => 50 ticks per microsecond.
 * The counter counts DOWN and wraps; unsigned subtraction of two
 * snapshots gives the elapsed tick count correctly across the wrap.
 * Requires usec_timer_start() to have been called once(done in main())
 */
void delay_us(alt_u32 us)
{
	alt_32 start = usec_timer_snap();
	alt_32 ticks = us * 50u;

	/* (start - now) is the number o f ticks elpased because the timer counts
	 * down thealt_32 arithmetic wrap mod 2^32 automatically. */

	while((start - usec_timer_snap()) < ticks);
}

void delay_ms(alt_32 ms)
{
	while(ms--)
		delay_us(1000u);
}

void timer_isr(void* context, alt_u32 id)
{
	// clear timer interrupt
	IOWR_ALTERA_AVALON_TIMER_STATUS(TIMER_0_BASE, 0);

	
	if (timer_1SECcount > 0) timer_1SECcount-- ;
	if (timer_100mcount > 0) timer_100mcount-- ;
	if (timer_150mcount > 0) timer_150mcount-- ;
}

static volatile char u0_frame;	// current UART0 line is an LRF frame

void debug_isr(void* context, unsigned int id)
{
	char ch;
	int status;
	
	status = IORD_ALTERA_AVALON_UART_STATUS(UART_0_BASE);
	/* clear any error flags set at the device */
	IOWR_ALTERA_AVALON_UART_STATUS(UART_0_BASE, 0);

	/* process a read irq */
	if (status & ALTERA_AVALON_UART_STATUS_RRDY_MSK)
	{
		ch = IORD_ALTERA_AVALON_UART_RXDATA(UART_0_BASE);

		/* A line starting with '>' is an LRF 6019 host frame: kept exactly
		 * as sent (case-sensitive ids), no echo, LF ignored. Any other line
		 * is a console command: upper-cased and echoed as before. */
		if (ch == 0x0a && (debug_st.string_cnt == 0 || debug_st.cmdstring[debug_st.string_cnt - 1] == 0x0d))
			return;			// LF of a CR/LF ending: ignore
		if (debug_st.string_cnt == 0) u0_frame = (ch == '>');
		if (u0_frame) {
			if (ch == 0x0a) return;
			if (ch == 0x0d || debug_st.string_cnt < 63) debug_st.cmdstring[debug_st.string_cnt++] = ch;
			if (ch == 0x0d) { debug_st.completed = 1; u0_frame = 0; }
			return;
		}

		if (is_lower(ch)) ch = to_upper(ch);	
		rsPutcPort0(ch);
	    
		if (ch == 0x08){		// if Backspace
			rsPutcPort0(0x20);	// Space
			rsPutcPort0(0x08);	// Backspace
			if (debug_st.string_cnt > 0){
				debug_st.string_cnt--;
				debug_st.cmdstring[debug_st.string_cnt] = '\0';
			}
		}
		else{
			debug_st.cmdstring[debug_st.string_cnt] = ch;
			if (ch == 0x0d)	debug_st.completed = 1; // enter
			debug_st.string_cnt++;
		}			
	}	
}

void uart1_isr(void* context, unsigned int id)
{
	char ch, b_ch;
	int status;

	status = IORD_ALTERA_AVALON_UART_STATUS(UART_1_BASE);
	/* clear any error flags set at the device */
	IOWR_ALTERA_AVALON_UART_STATUS(UART_1_BASE, 0);
	
	if (status & ALTERA_AVALON_UART_STATUS_RRDY_MSK)
	{
		ch = IORD_ALTERA_AVALON_UART_RXDATA(UART_1_BASE);	
		if (ch == 0x79) bp_write(TXM_UART_ST_CS, 0x79) ; 
		uart1_st.cmdstring[uart1_st.string_cnt] = ch;
		
		if (uart1_st.cmdstring[uart1_st.string_cnt - 1] == 0xbb && uart1_st.cmdstring[uart1_st.string_cnt] == 0xcc)	{
			uart1_st.completed = 1; 
		}
		uart1_st.string_cnt++;
	}	
}


