/*------------------------------------------------------------------------------
	rx_filter.c  -  RX histogram noise filter / target detector

	See rx_filter.h for the method. Memory is tight, so nothing keeps the
	histogram or a threshold table: the long RAM is read twice (noise per
	block, one block ahead of the detection; a lane is read a third time
	only when it holds a bin above its clip level), the 4-bin boxcar in
	registers. All math is 32-bit integer; values marked _q8 are x256
	fixed point.
------------------------------------------------------------------------------*/
#include "main.H"
#include "rx_filter.h"

extern alt_32 usec_timer_snap(void);

#if (RXF_FIRST_BIN % 4u) != 0u || ((RXF_LAST_BIN + 1u) % 4u) != 0u || (RXF_BLK % 4u) != 0u
#error rx_filter: the scan must hold whole groups of 4 bins (one per lane)
#endif
#if RXF_W != 4u
#error rx_filter: the boxcar is 4 registers
#endif

#define RXF_HIT_SUM		1u		/* 4-bin sum >= T4 */
#define RXF_HIT_BIN		2u		/* a bin in the window >= its lane threshold T1 */

typedef struct {
	unsigned int bin;		/* boxcar position: window = bin-1 .. bin+2 */
	unsigned int sum;		/* W-bin sum */
	unsigned int left;		/* sum one bin nearer */
	unsigned int right;		/* sum one bin farther */
	unsigned int peak;		/* highest single bin inside the boxcar */
	unsigned int hit;		/* RXF_HIT_* that fired while it was the candidate */
} rxf_target;

typedef struct {
	unsigned int mu_q8[4];	/* clipped noise mean per lane (bin mod 4) */
	unsigned int kept[4];	/* bins kept per lane */
	unsigned int mw_q8;		/* expected 4-bin sum = sum of the lane means */
	unsigned int t4;		/* threshold on the 4-bin sum */
	unsigned int t1[4];		/* threshold per single bin, per lane */
} rxf_blk;

static unsigned int rxf_alpha_x10 = RXF_ALPHA_X10_DEF;
static unsigned int rxf_beta      = RXF_BETA_DEF;
static unsigned int rxf_targets   = RXF_TARGETS_DEF;

#define RXF_NBLK	(RXF_LAST_BIN / RXF_BLK + 1u)
static rxf_target rxf_res[RXF_MAX_TARGETS];		/* last result, near to far */
static unsigned int rxf_res_n;
static unsigned int rxf_a_q8;					/* alpha in q8, set by rxf_detect() */
static unsigned int rxf_b1min;					/* threshold minimum (1% of pulses), set by rxf_detect() */

/* The long RAM is read directly (as bp_read does), one word = bins 2w
 * (upper half) and 2w+1 (lower half). The Nios II/e takes ~6 clocks an
 * instruction, so the hot loops take 4 bins (2 words, one bin per lane)
 * per turn. */
#define RXF_WORD(w)	IORD(NP_0_BASE, DP_ACCU_ADD_CS + (w))

static unsigned int rxf_bin(unsigned int b)
{
	unsigned int d = RXF_WORD(b >> 1);
	return (b & 1u) ? (d & 0xffffu) : (d >> 16);
}

/* integer sqrt of v < 4 * top (top = a power of 4) */
static unsigned int isqrt32(unsigned int v, unsigned int top)
{
	unsigned int r = 0u, bit = top;

	while (bit > v) bit >>= 2;
	while (bit) {
		if (v >= r + bit) { v -= r + bit; r = (r >> 1) + bit; }
		else r >>= 1;
		bit >>= 2;
	}
	return r;
}

/* sqrt of a q8 value, result in q8 to 1/32 (noise means up to ~1000
 * counts per bin take 9..12 steps), coarser above 2^22 */
static unsigned int sqrt_q8(unsigned int x_q8)
{
	return (x_q8 < 0x400000u) ? (isqrt32(x_q8 << 2, 1u << 22) << 3) : (isqrt32(x_q8, 1u << 30) << 4);
}

/* sum / n in q8; a full lane of a block (32 bins) needs no division */
static unsigned int mean_q8(unsigned int sum, unsigned int n)
{
	if (n == RXF_BLK / 4u) return sum << 3;
	if (n == 0u) return 0u;
	if (sum < 0x1000000u) return (sum << 8) / n;
	return (sum / n) * 256u + ((sum % n) * 256u) / n;
}

/* T = mean + alpha*sd + beta, rounded up, in counts (1..0xffff) */
static unsigned int rxf_thr(unsigned int m_q8, unsigned int sd_q8)
{
	unsigned int t = (m_q8 + ((rxf_a_q8 * sd_q8) >> 8) + 255u) / 256u + rxf_beta;

	if (t == 0u) t = 1u;
	return (t > 0xffffu) ? 0xffffu : t;
}

/* ---- 1, 3: noise per block and lane, thresholds ---------------------- */

/* One lane l (bins lo+l, lo+l+4, .. <= hi) of a block: plain mean from
 * pass 1 (s, n bins, highest bin mx), then, only if a bin is above
 * mean + 3 sd + 1, the mean of the bins at or below that (signal
 * excluded). Returns the mean (q8); *sd = its sqrt, *kept = bins used. */
static unsigned int rxf_lane(unsigned int lo, unsigned int hi, unsigned int l, unsigned int s,
                             unsigned int mx, unsigned int n, unsigned int *sd, unsigned int *kept)
{
	unsigned int mu = mean_q8(s, n), clip, b, v, ks = 0u, kc = 0u;

	*sd = sqrt_q8(mu);
	*kept = n;
	clip = (mu + RXF_CLIP_SIGMA * *sd + 255u) / 256u + 1u;
	if (mx <= clip) return mu;
	for (b = lo + l; b <= hi; b += 4u) {
		v = rxf_bin(b);
		if (v <= clip) { ks += v; kc++; }
	}
	*kept = kc;
	if (kc == 0u) return mu;
	mu = mean_q8(ks, kc);
	*sd = sqrt_q8(mu);
	return mu;
}

/* Block k: lane means and the thresholds
 *   T1 (one bin)    = lane mean + alpha*sqrt(lane mean) + beta
 *   T4 (4-bin sum)  = MW + alpha*sqrt(MW) + beta,  MW = sum of the 4 lane means
 * The four TDC phases give bins of unequal width, so each lane has its
 * own noise level; a 4-bin window holds one bin of each. */
static void rxf_block(unsigned int k, rxf_blk *o)
{
	unsigned int lo = k * RXF_BLK, hi = lo + RXF_BLK - 1u, w, d, v, n, l, sd;
	unsigned int s0 = 0u, s1 = 0u, s2 = 0u, s3 = 0u, m0 = 0u, m1 = 0u, m2 = 0u, m3 = 0u;
	unsigned int s[4], m[4];

	if (lo < RXF_FIRST_BIN) lo = RXF_FIRST_BIN;
	if (hi > RXF_LAST_BIN) hi = RXF_LAST_BIN;
	o->mw_q8 = 0u;
	if (hi < lo) {
		for (l = 0u; l < 4u; l++) { o->mu_q8[l] = o->kept[l] = 0u; o->t1[l] = 0xffffu; }
		o->t4 = 0xffffu;
		return;
	}
	n = (hi - lo + 1u) >> 2;					/* bins per lane */
	for (w = lo >> 1; w < (hi >> 1); w += 2u) {	/* lo is a lane-0 bin: word w = lanes 0,1 */
		d = RXF_WORD(w);
		v = d >> 16;     s0 += v; if (v > m0) m0 = v;
		v = d & 0xffffu; s1 += v; if (v > m1) m1 = v;
		d = RXF_WORD(w + 1u);
		v = d >> 16;     s2 += v; if (v > m2) m2 = v;
		v = d & 0xffffu; s3 += v; if (v > m3) m3 = v;
	}
	s[0] = s0; s[1] = s1; s[2] = s2; s[3] = s3;
	m[0] = m0; m[1] = m1; m[2] = m2; m[3] = m3;
	for (l = 0u; l < 4u; l++) {
		o->mu_q8[l] = rxf_lane(lo, hi, l, s[l], m[l], n, &sd, &o->kept[l]);
		o->t1[l] = rxf_thr(o->mu_q8[l], sd);
		o->mw_q8 += o->mu_q8[l];
	}
	o->t4 = rxf_thr(o->mw_q8, sqrt_q8(o->mw_q8));
}

/* Thresholds of block k: t[0] = T4, t[1..4] = T1 of lanes 0..3; all 0
 * for a block outside the scan (k = -1 or past the end). */
static void __attribute__((noinline)) rxf_thr_blk(unsigned int k, unsigned int *t)
{
	rxf_blk o;
	unsigned int l;

	if (k >= RXF_NBLK) { for (l = 0u; l < 5u; l++) t[l] = 0u; return; }
	rxf_block(k, &o);
	t[0] = o.t4;
	for (l = 0u; l < 4u; l++) t[l + 1u] = o.t1[l];
}

/* The thresholds in use for block k: each the highest of blocks k-1, k
 * and k+1 (tw[0..2]), so a point near a block edge where the noise steps
 * up is not judged by the quieter block. Both are also at least
 * rxf_b1min (1% of the pulses fired). */
static void rxf_thr_use(unsigned int tw[3][5], unsigned int *t)
{
	unsigned int i, x;

	for (i = 0u; i < 5u; i++) {
		x = tw[0][i];
		if (tw[1][i] > x) x = tw[1][i];
		if (tw[2][i] > x) x = tw[2][i];
		t[i] = x;
	}
	for (i = 0u; i < 5u; i++) if (t[i] < rxf_b1min) t[i] = rxf_b1min;
}

/* ---- 4: nearest targets ---------------------------------------------- *
 * A position is "above" when its 4-bin sum reaches T4 or one of its 4
 * bins reaches its lane threshold T1 (a weak return fills a single bin).
 * A candidate moves to any higher sum found within RXF_MIN_SEP bins of
 * its current peak (while above). Past that distance a new target starts
 * only if it fell below in between or the sum is rising again; a falling
 * tail of one strong return is not a second target. */
typedef struct {
	rxf_target *out;
	rxf_target cand;
	unsigned int max, n, have, below, need_right, prev;
	unsigned int t4;		/* T4 in use */
	unsigned int hb;		/* newest bin of the last position that holds a bin hit */
} rxf_det;

/* Highest bin of the window of position c (bins c-1 .. c+2), read again
 * from the long RAM: only needed when a candidate is taken. */
static unsigned int rxf_peak(unsigned int c)
{
	unsigned int b, v, pk = 0u;

	for (b = c - 1u; b <= c + 2u; b++) {
		v = rxf_bin(b);
		if (v > pk) pk = v;
	}
	return pk;
}

/* Position c = b-2 (newest bin b) with sum s, prev = sum of position c-1.
 * Called only when the position is above or a candidate is open.
 * Returns 1 when `max` targets are found. */
static int __attribute__((noinline)) rxf_step(rxf_det *d, unsigned int b, unsigned int s, unsigned int prev)
{
	unsigned int c = b - 2u;
	unsigned int f = ((s >= d->t4) ? RXF_HIT_SUM : 0u) | ((b <= d->hb) ? RXF_HIT_BIN : 0u);

	if (!d->have) d->prev = prev;
	if (d->need_right) { d->cand.right = s; d->need_right = 0u; }

	if (d->have) {
		if (c - d->cand.bin <= RXF_MIN_SEP) {
			if (!f) d->below = 1u;
			else {
				d->cand.hit |= f;
				if (s > d->cand.sum) { f = d->cand.hit; goto take; }
			}
		} else if (!f) {
			d->out[d->n++] = d->cand; d->have = 0u;
			if (d->n == d->max) return 1;
		} else if (d->below || s > d->prev) {
			d->out[d->n++] = d->cand; d->have = 0u;
			if (d->n == d->max) return 1;
			goto take;
		}
	} else if (f) goto take;
	d->prev = s;
	return 0;
take:
	d->cand.bin = c; d->cand.sum = s; d->cand.left = d->prev; d->cand.right = s;
	d->cand.peak = rxf_peak(c); d->cand.hit = f;
	d->have = 1u; d->below = 0u; d->need_right = 1u;
	d->prev = s;
	return 0;
}

/* One bin v (bin number bb, lane threshold tl, p = the same lane's bin 4
 * bins back, which leaves the boxcar): single-bin test, new 4-bin sum,
 * then position bb-2 (window bb-3 .. bb). Bin bb lies in the windows of
 * the positions whose newest bin is bb .. bb+3, so a bin hit marks them
 * (hb). With no candidate open and nothing above, a bin costs ~11
 * instructions and no call; tf is T4, or 0 while a candidate is open so
 * that every position goes to rxf_step. A position uses T4 of the block
 * of its newest bin. */
#define RXF_LANE(v, bb, tl, p)													\
	do {																		\
		if ((v) >= (tl)) hb = (bb) + 3u;										\
		s2 = s + (v) - (p); (p) = (v);											\
		if (s2 >= tf || (bb) <= hb) {											\
			dt.hb = hb;															\
			if (rxf_step(&dt, (bb), s2, s)) return dt.n;						\
			tf = dt.have ? 0u : dt.t4;											\
		}																		\
		s = s2;																	\
	} while (0)

/* Noise and thresholds are worked out block by block just ahead of the
 * detection (blocks k-1, k, k+1 kept), so no table is stored. */
static unsigned int rxf_detect(rxf_target *out, unsigned int max)
{
	unsigned int b, x, v, k, s = 0u, s2, tf, hb = 0u;
	unsigned int p0 = 0u, p1 = 0u, p2 = 0u, p3 = 0u;
	unsigned int tw[3][5], t[5];
	rxf_det dt;

	if (max == 0u) return 0u;
	rxf_a_q8 = (rxf_alpha_x10 * 256u + 5u) / 10u;
	/* 261213b: both thresholds (T4 and each lane T1) are at least 1% of the
	 * pulses fired in this group (HZ_TYPE bits 3..0 = bundles of 150), at
	 * least 2: 1500 pulses -> 15, 750 -> 8, 150 -> 2. In the near-silent
	 * zone (about 28..222 m, noise 0..1/bin) T4 and T1 are otherwise only
	 * ~4..6, so a few stray counts made a target: the leak tail gave R1
	 * 25.0 m, C 8 on 71d69c1 (LAS 3, 40 dB). Far out the thresholds are
	 * ~130..360, far above this minimum. */
	rxf_b1min = ((bp_read(HZ_TYPE_CS) & 0xfu) * 150u + 99u) / 100u;
	if (rxf_b1min < 2u) rxf_b1min = 2u;
	dt.out = out; dt.max = max;
	dt.n = dt.have = dt.below = dt.need_right = dt.prev = 0u;

	k = RXF_FIRST_BIN / RXF_BLK;
	rxf_thr_blk(k - 1u, tw[0]);
	rxf_thr_blk(k, tw[1]);
	rxf_thr_blk(k + 1u, tw[2]);
	rxf_thr_use(tw, t);
	dt.t4 = t[0];

	/* bins FIRST .. FIRST+2 only fill the boxcar (lanes 0..2); FIRST+3
	 * is the first full window (position FIRST+1) */
	x = RXF_WORD(RXF_FIRST_BIN >> 1);
	p0 = x >> 16; p1 = x & 0xffffu;
	x = RXF_WORD((RXF_FIRST_BIN >> 1) + 1u);
	p2 = x >> 16; v = x & 0xffffu;
	if (p0 >= t[1]) hb = RXF_FIRST_BIN + 3u;
	if (p1 >= t[2]) hb = RXF_FIRST_BIN + 4u;
	if (p2 >= t[3]) hb = RXF_FIRST_BIN + 5u;
	s = p0 + p1 + p2;
	tf = t[0];
	RXF_LANE(v, RXF_FIRST_BIN + 3u, t[4], p3);

	/* then 4 bins (lanes 0..3) per turn */
	for (b = RXF_FIRST_BIN + 4u; b < RXF_LAST_BIN; b += 4u) {
		if ((b >> 7) != k) {				/* next block */
			k = b >> 7;
			memcpy(tw[0], tw[1], sizeof(tw[0]) * 2u);
			rxf_thr_blk(k + 1u, tw[2]);
			rxf_thr_use(tw, t);
			dt.t4 = t[0];
			if (!dt.have) tf = t[0];
		}
		x = RXF_WORD(b >> 1);
		v = x >> 16;     RXF_LANE(v, b, t[1], p0);
		v = x & 0xffffu; RXF_LANE(v, b + 1u, t[2], p1);
		x = RXF_WORD((b >> 1) + 1u);
		v = x >> 16;     RXF_LANE(v, b + 2u, t[3], p2);
		v = x & 0xffffu; RXF_LANE(v, b + 3u, t[4], p3);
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
 * RXF <a x10> <b> <targets> set them, decimal: RXF 45 4 3 = alpha 4.5,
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

/* One RXD candidate line: the noise mean per bin of its block, the 4-bin
 * threshold used, and which test fired (HIT:S 4-bin sum, B single bin,
 * SB both). Own frame, so RXD's stack stays small while it filters. */
static void __attribute__((noinline)) rxf_dbg_line(unsigned int i, const rxf_target *tg)
{
	static const char *const hit[4] = { "-", "S", "B", "SB" };
	rxf_blk bk;
	unsigned int dm, k, tw[3][5], t[5];
	char a[12], line[96];

	dm = rxf_range_dm(tg);
	k = (tg->bin + 2u) / RXF_BLK;			/* block of the newest bin */
	rxf_block(k, &bk);
	rxf_thr_blk(k - 1u, tw[0]); rxf_thr_blk(k, tw[1]); rxf_thr_blk(k + 1u, tw[2]);
	rxf_thr_use(tw, t);
	rxf_put_q8(a, bk.mw_q8 >> 2);
	sprintf(line, "\r%c%2u BIN:%u R:%u.%u S:%u L:%u R:%u PK:%X MU:%s T:%u HIT:%s\n",
	        (i < rxf_targets) ? '*' : ' ', i + 1u, tg->bin, dm / 10u, dm % 10u,
	        tg->sum, tg->left, tg->right, tg->peak, a, t[0], hit[tg->hit & 3u]);
	rsPutnPort0((alt_u8 *)line);
}

/* RXD: detector internals on the histogram as it is (no power change).
 * Line 1: settings, candidates, filter time. Line 2: mean per bin for
 * each lane (TDC phase balance). Then every candidate (rxf_dbg_line). */
void rx_cmd_debug(void)
{
	rxf_target tg[RXF_MAX_CAND];
	unsigned int n, i, w, d, ln[4], nn[4];
	alt_u32 t0, us;
	char a[4][12], line[96];

	t0 = (alt_u32)usec_timer_snap();		/* 50 MHz, counts down */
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

	for (i = 0u; i < n; i++) rxf_dbg_line(i, &tg[i]);
}
