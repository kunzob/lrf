/*------------------------------------------------------------------------------
	rx_filter.h  -  RX histogram noise filter / target detector (Nios side)

	261209: replaces the fixed count floors (FPGA TRSD clipping, CNT > 8,
	MAX/LAS > 0x0A). Runs on the finished long-RAM histogram after the
	last bundle. Phase 1 lives in C; this code is the reference model for
	a later FPGA port.

	1 bin = 6.67 ns = 1 m. A return spans 4..6 bins.

	Steps (rx_filter.c):
	  1. noise mean over the scan window, clipped (targets excluded)
	  2. W-bin running sum (boxcar, matched to the pulse width)
	  3. threshold T = W*mean + alpha*sqrt(W*mean) + beta   (integer math)
	  4. local peaks above T, min separation RXF_MIN_SEP, nearest first
	  5. sub-bin range by 3-point parabolic interpolation on the sum
------------------------------------------------------------------------------*/
#ifndef RX_FILTER_H
#define RX_FILTER_H

#define RXF_FIRST_BIN		HIST_SCAN_FIRST_BIN	/* bins 0..19 excluded */
#define RXF_LAST_BIN		HIST_SCAN_LAST_BIN	/* last bin in long RAM */
#define RXF_W				5u		/* boxcar width in bins (odd) */
#define RXF_MIN_SEP			6u		/* min bins between two targets; tune after tests */
#define RXF_CLIP_SIGMA		3u		/* noise pass 2 drops bins > mean + 3 sd + 1 */
#define RXF_MAX_TARGETS		5u		/* upper limit of the 3|5 setting */
#define RXF_MAX_CAND		16u		/* RXD candidate list length */

#define RXF_ALPHA_X10_DEF	50u		/* alpha 5.0 */
#define RXF_BETA_DEF		4u		/* counts added to T (boxcar-sum units) */
#define RXF_TARGETS_DEF		3u		/* nearest 3 (or 5) targets */

void rx_measure_report(void);	/* MAX / LAS / STT: rails off, detect, TD/TDC + TN lines */
void rx_report_lines(void);		/* LAS <rate> between groups: result lines, no power change */
void rx_cmd_params(void);		/* RXF [alpha_x10 beta targets] */
void rx_cmd_debug(void);		/* RXD: noise, threshold, all candidates */
void rx_raw_dump(void);			/* CNT2: every non-zero bin in the window, no floor */

#endif
