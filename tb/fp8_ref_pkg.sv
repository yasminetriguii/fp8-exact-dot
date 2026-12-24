// Reference model. Deliberately shares no structure with the RTL:
//   operands   -> real numbers from the OFP8 value formulas
//   products   -> double precision (exact: at most 8 significant bits)
//   sum        -> two 64-bit integers, floor(p) and frac(p)*2^32
//   rounding   -> quotient/remainder against one half, on a 128-bit integer
`timescale 1ns/1ps
package fp8_ref_pkg;
  localparam real TWO32 = 4294967296.0;
  localparam int  K_FIN = 0, K_INF = 1, K_NAN = 2;
  // how the final rounding was resolved (used as coverage bins)
  localparam int  R_EXACT = 0, R_DOWN = 1, R_UP = 2, R_TIE_DOWN = 3, R_TIE_UP = 4, R_CARRY = 5;

  real val_tab  [2][256];
  int  kind_tab [2][256];

  function automatic void init_tables();
    for (int f = 0; f < 2; f++)
      for (int x = 0; x < 256; x++) begin
        int  e, m, mw, bias;
        real v;
        mw   = f ? 2 : 3;
        bias = f ? 15 : 7;
        m    = x & ((1 << mw) - 1);
        e    = (x & 127) >> mw;
        if (e == 0) v = (real'(m) / (2.0 ** mw)) * (2.0 ** (1 - bias));
        else        v = (1.0 + real'(m) / (2.0 ** mw)) * (2.0 ** (e - bias));
        kind_tab[f][x] = K_FIN;
        if (f == 0 && (x & 127) == 127) kind_tab[f][x] = K_NAN;
        if (f == 1 && e == 31)          kind_tab[f][x] = (m == 0) ? K_INF : K_NAN;
        if (kind_tab[f][x] != K_FIN) v = 0.0;
        val_tab[f][x] = (x & 128) ? -v : v;
      end
  endfunction

  // nearest FP8 code to a real (ties to even code), saturating, by table search
  function automatic bit [7:0] quantize(input bit f, input real r);
    real a, d, best;
    int  bi, hi;
    a = (r < 0.0) ? -r : r;
    best = 1.0e30; bi = 0; hi = f ? 123 : 126;
    for (int x = 0; x <= hi; x++) begin
      d = val_tab[f][x] - a;
      if (d < 0.0) d = -d;
      if (d < best || (d == best && !(x & 1))) begin best = d; bi = x; end
    end
    quantize = {(r < 0.0), 7'(bi)};
  endfunction

  class ref_acc;
    longint hi, lo;
    bit nan, pinf, ninf, ovf;
    int beats;

    function void clear();
      hi = 0; lo = 0; nan = 0; pinf = 0; ninf = 0; ovf = 0; beats = 0;
    endfunction

    function void add(input bit f, input bit [7:0] a, input bit [7:0] b);
      int  ka, kb;
      real p, fl;
      bit  s;
      ka = kind_tab[f][a]; kb = kind_tab[f][b];
      s  = a[7] ^ b[7];
      if (ka == K_NAN || kb == K_NAN) nan = 1;
      else if (ka == K_INF || kb == K_INF) begin
        if (a[6:0] == 0 || b[6:0] == 0) nan = 1;
        else if (s) ninf = 1;
        else        pinf = 1;
      end else begin
        p  = val_tab[f][a] * val_tab[f][b];
        fl = $floor(p);
        hi = hi + longint'(fl);
        lo = lo + longint'((p - fl) * TWO32);
      end
    endfunction

    function bit signed [127:0] total();
      bit signed [127:0] h, l;
      h = hi; l = lo;
      total = h * 128'sd4294967296 + l;
    endfunction

    // range is only checked at beat boundaries, as the hardware does
    function void end_beat();
      bit signed [127:0] t, lim;
      t = total(); lim = 128'sd1 <<< 79;
      beats++;
      if (t >= lim || t < -lim) ovf = 1;
    endfunction

    function void result(output bit [31:0] data, output bit inexact, output bit overflow, output int rclass);
      bit signed [127:0] t;
      bit        [127:0] mag, q, rem, half;
      int msb, k, e;
      bit s;
      inexact = 0; overflow = 0; rclass = R_EXACT;
      t = total();
      if (nan || (pinf && ninf)) data = 32'h7FC00000;
      else if (pinf)             data = 32'h7F800000;
      else if (ninf)             data = 32'hFF800000;
      else if (t == 0)           begin data = 32'h0; overflow = ovf; end
      else begin
        s   = (t < 0);
        mag = s ? -t : t;
        msb = 0;
        for (int i = 0; i < 128; i++) if (mag[i]) msb = i;
        k = msb - 23;
        if (k <= 0) q = mag << (-k);
        else begin
          q    = mag >> k;
          rem  = mag - (q << k);
          half = 128'd1 << (k - 1);
          inexact = (rem != 0);
          if (rem == 0)        rclass = R_EXACT;
          else if (rem < half) rclass = R_DOWN;
          else if (rem > half) begin rclass = R_UP; q = q + 1; end
          else if (q[0])       begin rclass = R_TIE_UP; q = q + 1; end
          else                 rclass = R_TIE_DOWN;
          if (q[24]) begin q = q >> 1; msb = msb + 1; rclass = R_CARRY; end
        end
        e    = msb - 32 + 127;
        data = {s, 8'(e), q[22:0]};
        overflow = ovf;
      end
    endfunction
  endclass
endpackage
