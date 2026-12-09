/*------------------------------------------------------------------------------
	rx_filter.c  -  RX histogram noise filter / target detector

	See rx_filter.h for the method. Memory is tight (about 6 KB of heap and
	stack left), so nothing keeps the histogram: the long RAM is read three
	times (noise pass 1, noise pass 2, detection) with a 5-bin ring buffer.
	All math is 32-bit integer; values marked _q8 are x256 fixed point.
------------------------------------------------------------------------------*/
#include "main.H"
#include "rx_filter.h"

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
	unsigned int b, v, sum = 0u, kept = 0u, sd_q8;

	rxf_word_idx = 0xffffffffu;
	nz->n = RXF_LAST_BIN - RXF_FIRST_BIN + 1u;
	for (b = RXF_FIRST_BIN; b <= RXF_LAST_BIN; b++) sum += hist_bin(b);
	nz->mu0_q8 = mean_q8(sum, nz->n);

	/* pass 2: drop bins that look like signal, re-average the rest */
	sd_q8 = sqrt_q8(nz->mu0_q8);
	nz->clip = (nz->mu0_q8 + RXF_CLIP_SIGMA * sd_q8 + 255u) / 256u + 1u;
	sum = 0u;
	for (b = RXF_FIRST_BIN; b <= RXF_LAST_BIN; b++) {
		v = hist_bin(b);
		if (v <= nz->clip) { sum += v; kept++; }
	}
	nz->kept = kept;
	nz->mu_q8 = kept ? mean_q8(sum, kept) : nz->mu0_q8;

	nz->mw_q8 = RXF_W * nz->mu_q8;
	nz->sw_q8 = sqrt_q8(nz->mw_q8);
	nz->t = (nz->mw_q8 + (rxf_alpha_x10 * nz->sw_q8) / 10u + 255u) / 256u + rxf_beta;
	if (nz->t == 0u) nz->t = 1u;
}

/* ---- 4: nearest targets above T ------------------------------------ *
 * A candidate moves to any higher sum found within RXF_MIN_SEP bins of
 * its current peak. Past that distance a new target starts only if the sum went
 * below T in between or is rising again; a falling tail of one strong
 * return is not a second target. Returns the number found (<= max).   */
static unsigned int rxf_detect(unsigned int t, rxf_target *out, unsigned int max)
{
	unsigned int ring[RXF_W];
	unsigned int b, k, s = 0u, prev = 0u, c, v, pk;
	unsigned int n = 0u, have = 0u, below = 0u, need_right = 0u, ri = 0u;
	rxf_target cand = { 0u, 0u, 0u, 0u, 0u };

	if (max == 0u) return 0u;
	rxf_word_idx = 0xffffffffu;
	for (k = 0u; k < RXF_W; k++) ring[k] = 0u;

	for (b = RXF_FIRST_BIN; b <= RXF_LAST_BIN; b++) {
		v = hist_bin(b);
		s = s - ring[ri] + v;
		ring[ri] = v;
		if (++ri == RXF_W) ri = 0u;			/* no hw divide on this Nios */
		if (b < RXF_FIRST_BIN + RXF_W - 1u) continue;

		c = b - RXF_W / 2u;					/* boxcar centre */
		if (need_right) { cand.right = s; need_right = 0u; }

		if (have) {
			if (c - cand.bin <= RXF_MIN_SEP) {
				if (s < t) below = 1u;
				else if (s > cand.sum) goto take;
			} else if (s < t) {
				out[n++] = cand; have = 0u;
				if (n == max) return n;
			} else if (below || s > prev) {
				out[n++] = cand; have = 0u;
				if (n == max) return n;
				goto take;
			}
		} else if (s >= t) goto take;
		prev = s;
		continue;
take:
		for (pk = 0u, k = 0u; k < RXF_W; k++) if (ring[k] > pk) pk = ring[k];
		cand.bin = c; cand.sum = s; cand.left = prev; cand.right = s; cand.peak = pk;
		have = 1u; below = 0u; need_right = 1u;
		prev = s;
	}
	if (have) out[n++] = cand;
	return n;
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

/* MAX / LAS / STT. Line 1 keeps the old TD/TDC format with the nearest
 * target (TD = range bin, TDC = peak bin count), 0/0 when none.
 * Line 2: TN:<n>, then R<i>:<m.d>, C<i>:<peak hex> near to far.       */
void rx_measure_report(void)
{
	rxf_noise nz;
	rxf_target tg[RXF_MAX_TARGETS];
	unsigned int n, i, dm;
	char line[48];

	bp_write(PWR_SAVE_CS, 0x1);				/* end of shot: TXM/RXM off */
	waiting(100);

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
	char a[16], b[16], line[96];

	rxf_noise_estimate(&nz);
	n = rxf_detect(nz.t, tg, RXF_MAX_CAND);

	rxf_put_q8(a, nz.mu0_q8);
	rxf_put_q8(b, nz.mu_q8);
	sprintf(line, "\n\rRXD N:%u MU0:%s CLIP:%u KEPT:%u MU:%s\n", nz.n, a, nz.clip, nz.kept, b);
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
