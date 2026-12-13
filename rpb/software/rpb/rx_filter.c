/*------------------------------------------------------------------------------
	rx_filter.c  -  RX histogram noise filter / target detector

	See rx_filter.h for the method. Memory is tight, so nothing keeps the
	histogram: the long RAM is read three times (noise pass 1 and 2 per
	block, detection), the 4-bin boxcar in registers. One threshold per
	128-bin block is kept (rxf_tb). All math is 32-bit integer; values
	marked _q8 are x256 fixed point.
------------------------------------------------------------------------------*/
#include "main.H"
#include "rx_filter.h"

extern alt_32 usec_timer_snap(void);

typedef struct {
	unsigned int bin;		/* boxcar position: window = bin-1 .. bin+2 */
	unsigned int sum;		/* W-bin sum */
	unsigned int left;		/* sum one bin nearer */
	unsigned int right;		/* sum one bin farther */
	unsigned int peak;		/* highest single bin inside the boxcar */
} rxf_target;

typedef struct {
	unsigned int n;			/* bins in the block (inside the window) */
	unsigned int mu0_q8;	/* plain mean */
	unsigned int clip;		/* pass 2 keeps bins <= clip */
	unsigned int kept;		/* bins kept by pass 2 */
	unsigned int mu_q8;		/* noise mean per bin */
	unsigned int t;			/* threshold on the W-bin sum */
} rxf_blk;

static unsigned int rxf_alpha_x10 = RXF_ALPHA_X10_DEF;
static unsigned int rxf_beta      = RXF_BETA_DEF;
static unsigned int rxf_targets   = RXF_TARGETS_DEF;

#define RXF_NBLK	(RXF_LAST_BIN / RXF_BLK + 1u)
static alt_u16 rxf_tb[RXF_NBLK];				/* threshold per block */
static rxf_target rxf_res[RXF_MAX_TARGETS];		/* last result, near to far */
static unsigned int rxf_a_q8;					/* alpha in q8, set by rxf_noise_all() */
static unsigned int rxf_res_n;

/* The long RAM is read directly (as bp_read does), one word = bins 2w
 * (upper half) and 2w+1 (lower half). The Nios II/e takes ~6 clocks an
 * instruction, so the hot loops take two bins per read. */
#define RXF_WORD(w)	IORD(NP_0_BASE, DP_ACCU_ADD_CS + (w))

static unsigned int rxf_bin(unsigned int b)
{
	unsigned int d = RXF_WORD(b >> 1);
	return (b & 1u) ? (d & 0xffffu) : (d >> 16);
}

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

/* sum / n in q8, one division while sum < 2^24 */
static unsigned int mean_q8(unsigned int sum, unsigned int n)
{
	if (n == 0u) return 0u;
	if (sum < 0x1000000u) return (n == RXF_BLK) ? (sum << 8) / RXF_BLK : (sum << 8) / n;	/* full block: no division */
	return (sum / n) * 256u + ((sum % n) * 256u) / n;
}

/* ---- 1..3: noise per block and threshold ---------------------------- */

/* Sum of the bins lo..hi that are <= clip; *kept = how many. */
static unsigned int rxf_sum(unsigned int lo, unsigned int hi, unsigned int clip, unsigned int *kept)
{
	unsigned int w, d, v, sum = 0u, k = 0u;

	if (lo & 1u) { v = rxf_bin(lo); if (v <= clip) { sum += v; k++; } lo++; }
	if (lo <= hi && !(hi & 1u)) { v = rxf_bin(hi); if (v <= clip) { sum += v; k++; } hi--; }
	if (lo < hi) {
		for (w = lo >> 1; w <= (hi >> 1); w++) {
			d = RXF_WORD(w);
			v = d >> 16;     if (v <= clip) { sum += v; k++; }
			v = d & 0xffffu; if (v <= clip) { sum += v; k++; }
		}
	}
	*kept = k;
	return sum;
}

/* Block k: plain mean, then the mean of the bins <= mean + 3 sd + 1
 * (signal excluded), then T = W*mu + alpha*sqrt(W*mu) + beta. */
static void rxf_block(unsigned int k, rxf_blk *o)
{
	unsigned int lo = k * RXF_BLK, hi = lo + RXF_BLK - 1u, s, kept, sd, mw, sw;

	if (lo < RXF_FIRST_BIN) lo = RXF_FIRST_BIN;
	if (hi > RXF_LAST_BIN) hi = RXF_LAST_BIN;
	o->n = (hi >= lo) ? hi - lo + 1u : 0u;
	if (o->n == 0u) { o->mu0_q8 = o->clip = o->kept = o->mu_q8 = 0u; o->t = 0xffffu; return; }

	s = rxf_sum(lo, hi, 0xffffffffu, &kept);
	o->mu0_q8 = mean_q8(s, o->n);
	sd = sqrt_q8(o->mu0_q8);
	o->clip = (o->mu0_q8 + RXF_CLIP_SIGMA * sd + 255u) / 256u + 1u;
	s = rxf_sum(lo, hi, o->clip, &kept);
	o->kept = kept;
	o->mu_q8 = kept ? mean_q8(s, kept) : o->mu0_q8;

	mw = RXF_W * o->mu_q8;
	sw = sqrt_q8(mw);
	o->t = (mw + ((rxf_a_q8 * sw) >> 8) + 255u) / 256u + rxf_beta;
	if (o->t == 0u) o->t = 1u;
	if (o->t > 0xffffu) o->t = 0xffffu;
}

static void rxf_noise_all(void)
{
	unsigned int k;
	rxf_blk b;

	rxf_a_q8 = (rxf_alpha_x10 * 256u + 5u) / 10u;
	for (k = 0u; k < RXF_NBLK; k++) {
		rxf_block(k, &b);
		rxf_tb[k] = (alt_u16)b.t;
	}
}

/* Threshold at block k: the highest of k and its two neighbours, so a
 * point near a block edge where the noise steps up is not judged by the
 * quieter block. */
static unsigned int rxf_tmax(unsigned int k)
{
	unsigned int t = rxf_tb[k];

	if (k > 0u && rxf_tb[k - 1u] > t) t = rxf_tb[k - 1u];
	if (k + 1u < RXF_NBLK && rxf_tb[k + 1u] > t) t = rxf_tb[k + 1u];
	return t;
}

/* ---- 4: nearest targets above T ------------------------------------ *
 * A candidate moves to any higher sum found within RXF_MIN_SEP bins of
 * its current peak. Past that distance a new target starts only if the
 * sum went below T in between or is rising again; a falling tail of one
 * strong return is not a second target. */
typedef struct {
	rxf_target *out;
	rxf_target cand;
	unsigned int t, max, n, have, below, need_right, prev, blk;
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

#if RXF_W != 4u
#error rxf_detect: the boxcar is 4 registers
#endif
static unsigned int rxf_max2(unsigned int a, unsigned int b) { return (a > b) ? a : b; }

/* Threshold for position c (its block, see rxf_tmax). */
#define RXF_T(c)																\
	do { if (((c) >> 7) != dt.blk) { dt.blk = (c) >> 7; dt.t = rxf_tmax(dt.blk); } } while (0)

/* One bin v: shift it into the boxcar r0 (newest) .. r3, then test
 * position c (window c-1 .. c+2). Noise bins with no open candidate cost
 * ~10 instructions. */
#define RXF_BIN(v, c)															\
	do {																		\
		s = s + (v) - r3; r3 = r2; r2 = r1; r1 = r0; r0 = (v);					\
		if (s < dt.t && !dt.have) dt.prev = s;									\
		else if (rxf_step(&dt, (c), s,											\
		         rxf_max2(rxf_max2(r0, r1), rxf_max2(r2, r3)))) return dt.n;	\
	} while (0)

static unsigned int rxf_detect(rxf_target *out, unsigned int max)
{
	unsigned int b, x, v, s = 0u, r0 = 0u, r1 = 0u, r2 = 0u, r3 = 0u;
	rxf_det dt;

	if (max == 0u) return 0u;
	dt.out = out; dt.max = max;
	dt.n = dt.have = dt.below = dt.need_right = dt.prev = 0u;
	dt.blk = 0xffffffffu; dt.t = 0xffffu;

	/* bins FIRST .. FIRST+2 only fill the boxcar */
	for (b = RXF_FIRST_BIN; b < RXF_FIRST_BIN + RXF_W - 1u; b++) {
		v = rxf_bin(b);
		s += v; r3 = r2; r2 = r1; r1 = r0; r0 = v;
	}
	/* single bins up to the next even bin, then two bins per word */
	for (; b & 1u; b++) {
		v = rxf_bin(b);
		RXF_T(b - 2u);
		RXF_BIN(v, b - 2u);
	}
	for (; b < RXF_LAST_BIN; b += 2u) {
		x = RXF_WORD(b >> 1);
		RXF_T(b - 2u);
		v = x >> 16;     RXF_BIN(v, b - 2u);
		v = x & 0xffffu; RXF_BIN(v, b - 1u);
	}
	if (b == RXF_LAST_BIN) {
		v = rxf_bin(b);
		RXF_T(b - 2u);
		RXF_BIN(v, b - 2u);
	}
	if (dt.have) out[dt.n++] = dt.cand;
	return dt.n;
}

/* ---- 5: range in 0.1 m, parabola through left / centre / right ----
 * The 4-bin window bin-1 .. bin+2 is centred at bin + 0.5.           */
static unsigned int rxf_range_dm(const rxf_target *tg)
{
	int l = (int)tg->left, m = (int)tg->sum, r = (int)tg->right;
	int den = 2 * (2 * m - l - r), num = 10 * (r - l), d = 0;

	if (den > 0) {
		d = (num >= 0) ? (num + den / 2) / den : -((-num + den / 2) / den);
		if (d > 5) d = 5;
		if (d < -5) d = -5;
	}
	return (unsigned int)((int)tg->bin * 10 + 5 + d);
}

static void rxf_put_q8(char *dst, unsigned int q8)
{
	sprintf(dst, "%u.%03u", q8 >> 8, ((q8 & 0xffu) * 1000u) >> 8);
}

/* Filter the histogram now in the long RAM; the result is kept for
 * rx_print_result(). LAS <rate> runs this, clears the RAM (ACL), then
 * prints while the next group accumulates. */
void rx_filter_run(void)
{
	rxf_noise_all();
	rxf_res_n = rxf_detect(rxf_res, rxf_targets);
}

/* Line 1 keeps the old TD/TDC format with the nearest target (TD = its
 * range rounded to 1 m, TDC = peak bin count), 0/0 when none.
 * Line 2: TN:<n>, then R<i>:<m.d>, C<i>:<peak hex> near to far. */
void rx_print_result(void)
{
	unsigned int i, dm;
	char line[48];

	if (rxf_res_n == 0u) rsPutnPort0((alt_u8 *)"\n\rTD:0, TDC:0\n");
	else {
		sprintf(line, "\n\rTD:%u, TDC:%x\n", (rxf_range_dm(&rxf_res[0]) + 5u) / 10u, rxf_res[0].peak);
		rsPutnPort0((alt_u8 *)line);
	}
	sprintf(line, "\rTN:%u", rxf_res_n);
	rsPutnPort0((alt_u8 *)line);
	for (i = 0u; i < rxf_res_n; i++) {
		dm = rxf_range_dm(&rxf_res[i]);
		sprintf(line, ", R%u:%u.%u, C%u:%X", i + 1u, dm / 10u, dm % 10u, i + 1u, rxf_res[i].peak);
		rsPutnPort0((alt_u8 *)line);
	}
	rsPutnPort0((alt_u8 *)"\n");
}

/* MAX / LAS / STT / last LAS group: TXM/RXM off, then filter and print. */
void rx_measure_report(void)
{
	bp_write(PWR_SAVE_CS, 0x1);				/* end of shot: TXM/RXM off */
	waiting(100);
	rx_filter_run();
	rx_print_result();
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
	sprintf(line, "\n\rRXF A:%u.%u B:%u K:%u W:%u BLK:%u SEP:%u BINS:%u-%u\n",
	        rxf_alpha_x10 / 10u, rxf_alpha_x10 % 10u, rxf_beta, rxf_targets,
	        RXF_W, RXF_BLK, RXF_MIN_SEP, RXF_FIRST_BIN, RXF_LAST_BIN);
	rsPutnPort0((alt_u8 *)line);
}

/* RXD: detector internals on the histogram as it is (no power change).
 * Line 1: settings, candidates, filter time. Line 2: mean per bin for
 * each position in a group of 4 bins (TDC phase balance). Then every
 * candidate with the noise mean of its block and the threshold used. */
void rx_cmd_debug(void)
{
	rxf_target tg[RXF_MAX_CAND];
	rxf_blk bk;
	unsigned int n, i, dm, w, d, ln[4], nn[4];
	alt_u32 t0, us;
	char a[4][12], line[96];

	t0 = (alt_u32)usec_timer_snap();		/* 50 MHz, counts down */
	rxf_noise_all();
	n = rxf_detect(tg, RXF_MAX_CAND);
	us = (t0 - (alt_u32)usec_timer_snap()) / 50u;	/* filter time; LAS <rate> needs it well below 80 ms */

	sprintf(line, "\n\rRXD BINS:%u-%u W:%u BLK:%u A:%u.%u B:%u CAND:%u US:%u\n",
	        RXF_FIRST_BIN, RXF_LAST_BIN, RXF_W, RXF_BLK,
	        rxf_alpha_x10 / 10u, rxf_alpha_x10 % 10u, rxf_beta, n, (unsigned int)us);
	rsPutnPort0((alt_u8 *)line);

	for (i = 0u; i < 4u; i++) ln[i] = nn[i] = 0u;
	for (w = (RXF_FIRST_BIN + 1u) >> 1; w <= (RXF_LAST_BIN >> 1); w++) {
		d = RXF_WORD(w);
		ln[(2u * w) & 3u] += d >> 16;            nn[(2u * w) & 3u]++;
		ln[(2u * w + 1u) & 3u] += d & 0xffffu;   nn[(2u * w + 1u) & 3u]++;
	}
	for (i = 0u; i < 4u; i++) rxf_put_q8(a[i], mean_q8(ln[i], nn[i]));
	sprintf(line, "\rLANE 4n:%s 4n+1:%s 4n+2:%s 4n+3:%s\n", a[0], a[1], a[2], a[3]);
	rsPutnPort0((alt_u8 *)line);

	for (i = 0u; i < n; i++) {
		dm = rxf_range_dm(&tg[i]);
		rxf_block(tg[i].bin / RXF_BLK, &bk);
		rxf_put_q8(a[0], bk.mu_q8);
		sprintf(line, "\r%c%2u BIN:%u R:%u.%u S:%u L:%u R:%u PK:%X MU:%s T:%u\n",
		        (i < rxf_targets) ? '*' : ' ', i + 1u, tg[i].bin, dm / 10u, dm % 10u,
		        tg[i].sum, tg[i].left, tg[i].right, tg[i].peak, a[0], rxf_tmax(tg[i].bin / RXF_BLK));
		rsPutnPort0((alt_u8 *)line);
	}
}
