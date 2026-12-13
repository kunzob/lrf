/*------------------------------------------------------------------------------
	rx_filter.h  -  RX histogram noise filter / target detector (Nios side)

	261209: replaces the fixed count floors (FPGA TRSD clipping, CNT > 8,
	MAX/LAS > 0x0A). Runs on the finished long-RAM histogram after the
	last bundle. Phase 1 lives in C; this code is the reference model for
	a later FPGA port.

	1 bin = 6.67 ns = 1 m. A return spans 4..6 bins.

	261213: 4-bin boxcar and one noise mean per 128-bin block. The four
	TDC clock phases give bins of unequal width (noise per bin about
	55/62/83/76 for bins 4n..4n+3); a 4-bin window holds one of each, so
	this cancels. The noise level changes with range (near zone quiet,
	hump at 0.5..1 km), so it is measured per block.

	261213b: at 62 dB a return fills a single bin (7374: 158 counts on a
	lane with noise ~82), which the 4-bin sum dilutes with 3 noise bins. A
	second test compares each bin with the noise of its own lane in its
	block; a position is above when either test passes. alpha 5.0. Both
	thresholds are at least 1% of the pulses fired (min 2).

	Steps (rx_filter.c):
	  1. per block and lane (bin mod 4): noise mean, clipped (targets excluded)
	  2. W-bin running sum (boxcar)
	  3. per block: T4 = MW + alpha*sqrt(MW) + beta on the sum (MW = sum of
	     the 4 lane means), T1 = m + alpha*sqrt(m) + beta per bin (m = its
	     lane mean); each the highest of its block and the two neighbours.
	     A position is above if its sum >= T4 or one of its bins >= T1.
	  4. local peaks above T, min separation RXF_MIN_SEP, nearest first
	  5. sub-bin range by 3-point parabolic interpolation on the sum
------------------------------------------------------------------------------*/
#ifndef RX_FILTER_H
#define RX_FILTER_H

#define RXF_FIRST_BIN		HIST_SCAN_FIRST_BIN	/* bins 0..27 excluded (laser-fire leak and its tail, see main.H) */
#define RXF_LAST_BIN		HIST_SCAN_LAST_BIN	/* last bin in long RAM */
#define RXF_W				4u		/* boxcar width in bins: one per TDC phase */
#define RXF_BLK				128u	/* bins per noise block */
#define RXF_MIN_SEP			6u		/* min bins between two targets; tune after tests */
#define RXF_CLIP_SIGMA		3u		/* noise pass 2 drops bins > mean + 3 sd + 1 */
#define RXF_MAX_TARGETS		5u		/* upper limit of the 3|5 setting */
#define RXF_MAX_CAND		8u		/* RXD candidate list length (on the stack) */

#define RXF_ALPHA_X10_DEF	50u		/* alpha 5.0. a1881f5 bench, 62 dB: 17/20 found (4.5: 18/20); receiver
									   covered: 0 false in 100 shots (4.5: 2 in 50) */
#define RXF_BETA_DEF		4u		/* counts added to T4 and T1 */
#define RXF_TARGETS_DEF		3u		/* nearest 3 (or 5) targets */

void rx_measure_report(void);	/* MAX / LAS / STT: rails off, filter, TD/TDC + TN lines */
void rx_filter_run(void);		/* filter the long RAM, keep the result */
void rx_print_result(void);		/* print the kept result: TD/TDC + TN lines */
void rx_cmd_params(void);		/* RXF [alpha_x10 beta targets] */
void rx_cmd_debug(void);		/* RXD: lane means, all candidates, block noise */

#endif
