/*------------------------------------------------------------------------------
	rx_filter.c  -  RX histogram noise filter / target detector

	See rx_filter.h for the method. Memory is tight (about 6 KB of heap and
	stack left), so nothing keeps the histogram: the long RAM is read three
	times (noise pass 1, noise pass 2, detection), the 5-bin boxcar in registers.
	All math is 32-bit integer; values marked _q8 are x256 fixed point.
------------------------------------------------------------------------------*/
#include "main.H"
#include "rx_filter.h"

extern alt_32 usec_timer_snap(void);

typedef struct {
	unsigned int bin;		/* boxcar centre = range in m */
	unsigned int sum;		/* W-bin sum at the centre */
	unsigned int left;		/* sum one bin nearer */
	unsigned int right;		/* sum one bin farther */
	unsigned int peak;		/* highest single bin inside the boxcar */
} rxf_target;

typedef struct {
	unsigned int n;			/* bins in the window */
	unsigned int mu0_q8;	/* plain mean */
	unsigned int clip;		/* pass 2 keeps bins <= clip */
	unsigned int kept;		/* bins kept by pass 2 */
	unsigned int mu_q8;		/* noise mean per bin */
	unsigned int mw_q8;		/* W * mean */
	unsigned int sw_q8;		/* sqrt(W * mean) */
	unsigned int t;			/* threshold on the W-bin sum */
} rxf_noise;

static unsigned int rxf_alpha_x10 = RXF_ALPHA_X10_DEF;
static unsigned int rxf_beta      = RXF_BETA_DEF;
static unsigned int rxf_targets   = RXF_TARGETS_DEF;

/* ---- histogram access: one bus read per word of two bins ------------ */
static unsigned int rxf_word_idx = 0xffffffffu;
static unsigned int rxf_word;

static unsigned int hist_bin(unsigned int bin)
{
	unsigned int w = bin >> 1;

	if (w != rxf_word_idx) {
		rxf_word = bp_read(DP_ACCU_ADD_CS + w);
		rxf_word_idx = w;
	}
	/* even bin = upper half-word, odd bin = lower (as CNT/MAX) */
	return (bin & 1u) ? (rxf_word & 0xffffu) : (rxf_word >> 16);
}

/* 261213 hot loops read the long RAM directly (as bp_read does) and take
 * both bins of a word per read: the Nios II/e takes ~6 clocks an
 * instruction, so a call per bin cost ~3 us a bin (~0.15-0.2 s for the three passes). */
#define RXF_WORD(w)	IORD(NP_0_BASE, DP_ACCU_ADD_CS + (w))

static unsigned int isqrt32(unsigned int v)
{
	unsigned int r = 0u, bit = 1u << 30;

	while (bit > v) bit >>= 2;
	while (bit) {
		if (v >= r + bit) { v -= r + bit; r = (r >> 1) + bit; }
		else r >>= 1;
		bit >>= 2;
	}
	return r;
}

/* sqrt of a q8 value, result in q8 (exact below 2^24, else coarse) */
static unsigned int sqrt_q8(unsigned int x_q8)
{
	return (x_q8 < 0x1000000u) ? isqrt32(x_q8 << 8) : (isqrt32(x_q8) << 4);
}

/* sum / n in q8 without 64-bit math (sum <= 15000 * 0xFFFF) */
static unsigned int mean_q8(unsigned int sum, unsigned int n)
{
	if (n == 0u) return 0u;
	return (sum / n) * 256u + ((sum % n) * 256u) / n;
}

/* ---- 1..3: noise mean and threshold -------------------------------- */
static void rxf_noise_estimate(rxf_noise *nz)
{
	unsigned int w, d, v, sum = 0u, kept = 0u, sd_q8;

	nz->n = RXF_LAST_BIN - RXF_FIRST_BIN + 1u;
	for (w = RXF_FIRST_BIN / 2u; w <= RXF_LAST_BIN / 2u; w++) {
		d = RXF_WORD(w);
		sum += (d >> 16) + (d & 0xffffu);
	}
	nz->mu0_q8 = mean_q8(sum, nz->n);

	/* pass 2: drop bins that look like signal, re-average the rest */
	sd_q8 = sqrt_q8(nz->mu0_q8);
	nz->clip = (nz->mu0_q8 + RXF_CLIP_SIGMA * sd_q8 + 255u) / 256u + 1u;
	sum = 0u;
	for (w = RXF_FIRST_BIN / 2u; w <= RXF_LAST_BIN / 2u; w++) {
		d = RXF_WORD(w);
		v = d >> 16;
		if (v <= nz->clip) { sum += v; kept++; }
		v = d & 0xffffu;
		if (v <= nz->clip) { sum += v; kept++; }
	}
	nz->kept = kept;
	nz->mu_q8 = kept ? mean_q8(sum, kept) : nz->mu0_q8;

	nz->mw_q8 = RXF_W * nz->mu_q8;
	nz->sw_q8 = sqrt_q8(nz->mw_q8);
	nz->t = (nz->mw_q8 + (rxf_alpha_x10 * nz->sw_q8) / 10u + 255u) / 256u + rxf_beta;
	if (nz->t == 0u) nz->t = 1u;
}

/* Detector state; the per-bin fast path keeps only the boxcar in registers
 * and calls rxf_step() when a sum reaches T or a candidate is open. */
typedef struct {
	rxf_target *out;
	rxf_target cand;
	unsigned int t, max, n, have, below, need_right, prev;
} rxf_det;

/* One boxcar position c with sum s (pk = highest bin in the boxcar).
 * Returns 1 when `max` targets are found. */
static int rxf_step(rxf_det *d, unsigned int c, unsigned int s, unsigned int pk)
{
	if (d->need_right) { d->cand.right = s; d->need_right = 0u; }

	if (d->have) {
		if (c - d->cand.bin <= RXF_MIN_SEP) {
			if (s < d->t) d->below = 1u;
			else if (s > d->cand.sum) goto take;
		} else if (s < d->t) {
			d->out[d->n++] = d->cand; d->have = 0u;
			if (d->n == d->max) return 1;
		} else if (d->below || s > d->prev) {
			d->out[d->n++] = d->cand; d->have = 0u;
			if (d->n == d->max) return 1;
			goto take;
		}
	} else if (s >= d->t) goto take;
	d->prev = s;
	return 0;
take:
	d->cand.bin = c; d->cand.sum = s; d->cand.left = d->prev; d->cand.right = s; d->cand.peak = pk;
	d->have = 1u; d->below = 0u; d->need_right = 1u;
	d->prev = s;
	return 0;
}

#if RXF_W != 5u || (RXF_FIRST_BIN & 1u) || !(RXF_LAST_BIN & 1u)
#error rxf_detect: 5-bin boxcar in registers, even first bin, odd last bin
#endif
#define RXF_MAX5(a,b,c,e,f)	rxf_max2(rxf_max2(rxf_max2(a, b), rxf_max2(c, e)), f)
static unsigned int rxf_max2(unsigned int a, unsigned int b) { return (a > b) ? a : b; }

/* One bin: shift v into the boxcar r0 (newest) .. r4, then test. c is the
 * boxcar centre (b - 2). Noise bins with no open candidate cost ~10
 * instructions: the 261213 rate loop needs the whole filter well inside
 * the 80 ms gap between groups. */
#define RXF_BIN(v, c)															\
	do {																		\
		s = s + (v) - r4; r4 = r3; r3 = r2; r2 = r1; r1 = r0; r0 = (v);			\
		if (s < dt.t && !dt.have) dt.prev = s;									\
		else if (rxf_step(&dt, (c), s, RXF_MAX5(r0, r1, r2, r3, r4))) return dt.n;	\
	} while (0)

/* ---- 4: nearest targets above T ------------------------------------ *
 * A candidate moves to any higher sum found within RXF_MIN_SEP bins of
 * its current peak. Past that distance a new target starts only if the sum went
 * below T in between or is rising again; a falling tail of one strong
 * return is not a second target. Returns the number found (<= max).   */
static unsigned int rxf_detect(unsigned int t, rxf_target *out, unsigned int max)
{
	unsigned int w, x, v, s = 0u, c, r0 = 0u, r1 = 0u, r2 = 0u, r3 = 0u, r4 = 0u;
	rxf_det dt;

	if (max == 0u) return 0u;
	dt.out = out; dt.t = t; dt.max = max;
	dt.n = dt.have = dt.below = dt.need_right = dt.prev = 0u;

	/* bins FIRST .. FIRST+3 only fill the boxcar */
	w = RXF_FIRST_BIN / 2u;
	x = RXF_WORD(w);     r1 = x >> 16; r0 = x & 0xffffu;
	x = RXF_WORD(w + 1u); r3 = r1; r2 = r0; r1 = x >> 16; r0 = x & 0xffffu;
	s = r0 + r1 + r2 + r3;
	/* from bin FIRST+4: full boxcar, centre c = bin - 2 */
	for (w = w + 2u, c = RXF_FIRST_BIN + 2u; w <= RXF_LAST_BIN / 2u; w++, c += 2u) {
		x = RXF_WORD(w);
		v = x >> 16;     RXF_BIN(v, c);
		v = x & 0xffffu; RXF_BIN(v, c + 1u);
	}
	if (dt.have) out[dt.n++] = dt.cand;
	return dt.n;
}

/* ---- 5: range in 0.1 m, parabola through left / centre / right ---- */
static unsigned int rxf_range_dm(const rxf_target *tg)
{
	int l = (int)tg->left, m = (int)tg->sum, r = (int)tg->right;
	int den = 2 * (2 * m - l - r), num = 10 * (r - l), d = 0;

	if (den > 0) {
		d = (num >= 0) ? (num + den / 2) / den : -((-num + den / 2) / den);
		if (d > 5) d = 5;
		if (d < -5) d = -5;
	}
	return (unsigned int)((int)tg->bin * 10 + d);
}

static void rxf_put_q8(char *dst, unsigned int q8)
{
	sprintf(dst, "%u.%03u", q8 >> 8, ((q8 & 0xffu) * 1000u) >> 8);
}

/* One result: line 1 keeps the old TD/TDC format with the nearest target
 * (TD = range bin, TDC = peak bin count), 0/0 when none.
 * Line 2: TN:<n>, then R<i>:<m.d>, C<i>:<peak hex> near to far.
 * No power change: LAS <rate> calls it between groups with TXM/RXM on. */
void rx_report_lines(void)
{
	rxf_noise nz;
	rxf_target tg[RXF_MAX_TARGETS];
	unsigned int n, i, dm;
	char line[48];

	rxf_noise_estimate(&nz);
	n = rxf_detect(nz.t, tg, rxf_targets);

	if (n == 0u) rsPutnPort0((alt_u8 *)"\n\rTD:0, TDC:0\n");
	else {
		sprintf(line, "\n\rTD:%u, TDC:%x\n", tg[0].bin, tg[0].peak);
		rsPutnPort0((alt_u8 *)line);
	}
	sprintf(line, "\rTN:%u", n);
	rsPutnPort0((alt_u8 *)line);
	for (i = 0u; i < n; i++) {
		dm = rxf_range_dm(&tg[i]);
		sprintf(line, ", R%u:%u.%u, C%u:%X", i + 1u, dm / 10u, dm % 10u, i + 1u, tg[i].peak);
		rsPutnPort0((alt_u8 *)line);
	}
	rsPutnPort0((alt_u8 *)"\n");
}

/* MAX / LAS / STT / last LAS group: TXM/RXM off, then the result lines. */
void rx_measure_report(void)
{
	bp_write(PWR_SAVE_CS, 0x1);				/* end of shot: TXM/RXM off */
	waiting(100);
	rx_report_lines();
	waiting(100);
}

static int rxf_dec(const unsigned char *s, unsigned int max, unsigned int *v)
{
	unsigned int x = 0u;

	if (!s || !*s) return 0;
	for (; *s; s++) {
		if (*s < '0' || *s > '9') return 0;
		x = x * 10u + (unsigned int)(*s - '0');
		if (x > max) return 0;
	}
	*v = x;
	return 1;
}

/* RXF                       print the settings
 * RXF <a x10> <b> <targets> set them, decimal: RXF 50 4 3 = alpha 5.0,
 *                           beta 4, nearest 3. targets is 3 or 5.      */
void rx_cmd_params(void)
{
	unsigned int a, b, k;
	char line[80];

	if (debug_st.argc == 4u) {
		if (!rxf_dec(debug_st.argv[1], 999u, &a) || !rxf_dec(debug_st.argv[2], 65535u, &b) ||
		    !rxf_dec(debug_st.argv[3], 5u, &k) || (k != 3u && k != 5u)) {
			rsPutnPort0((alt_u8 *)"\n\rRXF ARG ERR (RXF <alpha x10> <beta> <3|5>)\n");
			return;
		}
		rxf_alpha_x10 = a; rxf_beta = b; rxf_targets = k;
	} else if (debug_st.argc != 1u) {
		rsPutnPort0((alt_u8 *)"\n\rRXF ARG ERR (RXF <alpha x10> <beta> <3|5>)\n");
		return;
	}
	sprintf(line, "\n\rRXF A:%u.%u B:%u K:%u W:%u SEP:%u BINS:%u-%u\n",
	        rxf_alpha_x10 / 10u, rxf_alpha_x10 % 10u, rxf_beta, rxf_targets,
	        RXF_W, RXF_MIN_SEP, RXF_FIRST_BIN, RXF_LAST_BIN);
	rsPutnPort0((alt_u8 *)line);
}

/* RXD: detector internals on the histogram as it is (no power change). */
void rx_cmd_debug(void)
{
	rxf_noise nz;
	rxf_target tg[RXF_MAX_CAND];
	unsigned int n, i, dm;
	alt_u32 t0, us;
	char a[16], b[16], line[96];

	t0 = (alt_u32)usec_timer_snap();		/* 50 MHz, counts down */
	rxf_noise_estimate(&nz);
	n = rxf_detect(nz.t, tg, RXF_MAX_CAND);
	us = (t0 - (alt_u32)usec_timer_snap()) / 50u;	/* filter time; LAS <rate> needs it well below 80 ms */

	rxf_put_q8(a, nz.mu0_q8);
	rxf_put_q8(b, nz.mu_q8);
	sprintf(line, "\n\rRXD N:%u MU0:%s CLIP:%u KEPT:%u MU:%s US:%lu\n", nz.n, a, nz.clip, nz.kept, b, (unsigned long)us);
	rsPutnPort0((alt_u8 *)line);
	rxf_put_q8(a, nz.mw_q8);
	rxf_put_q8(b, nz.sw_q8);
	sprintf(line, "\rW:%u MW:%s SW:%s A:%u.%u B:%u T:%u CAND:%u\n", RXF_W, a, b,
	        rxf_alpha_x10 / 10u, rxf_alpha_x10 % 10u, rxf_beta, nz.t, n);
	rsPutnPort0((alt_u8 *)line);
	for (i = 0u; i < n; i++) {
		dm = rxf_range_dm(&tg[i]);
		sprintf(line, "\r%c%2u BIN:%u R:%u.%u S:%u L:%u R:%u PK:%X\n",
		        (i < rxf_targets) ? '*' : ' ', i + 1u, tg[i].bin, dm / 10u, dm % 10u,
		        tg[i].sum, tg[i].left, tg[i].right, tg[i].peak);
		rsPutnPort0((alt_u8 *)line);
	}
}

/* CNT2: raw long-RAM dump of the scan window, every non-zero bin, no
 * floor and no offset: "bin, count(hex)" as CNT prints it.            */
void rx_raw_dump(void)
{
	unsigned int b, v;
	char line[24];

	rsPutnPort0((alt_u8 *)"\n");
	rxf_word_idx = 0xffffffffu;
	for (b = RXF_FIRST_BIN; b <= RXF_LAST_BIN; b++) {
		v = hist_bin(b);
		if (v == 0u) continue;
		sprintf(line, "\n\r %u, %04X ", b, v);
		rsPutnPort0((alt_u8 *)line);
	}
}
