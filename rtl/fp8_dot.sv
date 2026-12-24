// Streaming FP8 dot product with a selectable accumulator.
//
//   ACC_PREC = 0  : exact fixed-point accumulation, one rounding at the end
//   ACC_PREC = 24 : accumulator rounded to 24 significant bits every beat (FP32-like)
//   ACC_PREC = 8  : accumulator rounded to  8 significant bits every beat (BF16-like)
//
// Fixed-point grid: bit 0 weighs 2^-32, the smallest non-zero E5M2 product.
// Largest product: 57344^2 = 49*2^26 = 49*2^58 grid units < 2^64.
// The accumulator is 64 magnitude bits + GUARD bits + sign.
//
// Pipeline (latency 5): decode/multiply | align/add lanes | accumulate | normalize | round
// One global enable stalls every stage when the result register is blocked.
`timescale 1ns/1ps
`include "fault_hooks.svh"
module fp8_dot #(
  parameter int LANES    = 4,
  parameter int GUARD    = 15,
  parameter int ACC_PREC = 0
) (
  input  logic               clk,
  input  logic               rst_n,
  input  logic               in_valid,
  output logic               in_ready,
  input  logic               in_last,
  input  logic               in_fmt,
  input  logic [8*LANES-1:0] in_a,
  input  logic [8*LANES-1:0] in_b,
  output logic               out_valid,
  input  logic               out_ready,
  output logic [31:0]        out_data,
  output logic               out_inexact,
  output logic               out_overflow
);
  localparam int FX = 64;
  localparam int SW = FX + 1 + $clog2(LANES);
  localparam int AW = FX + 1 + GUARD;

  logic adv;
  assign adv      = !(out_valid && !out_ready);
  assign in_ready = adv;

  // ---------------------------------------------------------------- stage 1
  logic [LANES-1:0] d_sign, d_nan, d_pinf, d_ninf;
  logic [7:0]       d_sig [LANES];
  logic [5:0]       d_es  [LANES];

  genvar g;
  generate
    for (g = 0; g < LANES; g = g + 1) begin : lane
      logic sa, sb, na, nb, ia, ib, za, zb, inf;
      logic [3:0] ma, mb;
      logic [4:0] ea, eb;
      fp8_decode da (.fmt(in_fmt), .x(in_a[8*g +: 8]), .sign(sa), .sig(ma), .exp(ea),
                     .is_nan(na), .is_inf(ia), .is_zero(za));
      fp8_decode db (.fmt(in_fmt), .x(in_b[8*g +: 8]), .sign(sb), .sig(mb), .exp(eb),
                     .is_nan(nb), .is_inf(ib), .is_zero(zb));
      always_comb begin
        d_sign[g] = `FLT(10, sa ^ sb, sa | sb);
        d_sig[g]  = ma * mb;
        d_es[g]   = {1'b0, ea} + {1'b0, eb};
        d_nan[g]  = na | nb | `FLT(6, (ia & zb) | (ib & za), 1'b0);
        inf       = (ia | ib) & ~d_nan[g];
        d_pinf[g] = inf & ~d_sign[g];
        d_ninf[g] = inf &  d_sign[g];
      end
    end
  endgenerate

  logic             s1_v, s1_last, s1_fmt, s1_nan, s1_pinf, s1_ninf;
  logic [LANES-1:0] s1_sign;
  logic [7:0]       s1_sig [LANES];
  logic [5:0]       s1_es  [LANES];

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)   s1_v <= 1'b0;
    else if (adv) s1_v <= in_valid;

  always_ff @(posedge clk)
    if (adv) begin
      s1_last <= in_last;
      s1_fmt  <= in_fmt;
      s1_sign <= d_sign;
      s1_sig  <= d_sig;
      s1_es   <= d_es;
      s1_nan  <= |d_nan;
      s1_pinf <= |d_pinf;
      s1_ninf <= |d_ninf;
    end

  // ---------------------------------------------------------------- stage 2
  logic signed [SW-1:0] a_sum, a_term;
  logic        [FX-1:0] a_mag;
  logic        [5:0]    a_sh;
  logic                 a_fmt;

  always_comb begin
    a_fmt = `FLT(24, s1_fmt, in_fmt);
    a_sum = '0;
    for (int i = 0; i < LANES; i++) begin
      // E4M3: 2^(es-20) relative to 2^-32 -> es+12.  E5M2: 2^(es-34) -> es-2.
      a_sh   = a_fmt ? (s1_es[i] - 6'd2) : (s1_es[i] + 6'd12);
      a_sh   = `FLT(11, a_sh, {1'b0, a_sh[4:0]});
      a_mag  = {{(FX-8){1'b0}}, s1_sig[i]} << a_sh;
      a_term = $signed({{(SW-FX){1'b0}}, a_mag});
      if (s1_sign[i]) a_term = `FLT(13, -a_term, ((i == 2) ? ~a_term : -a_term));
      a_sum  = a_sum + a_term;
    end
    a_sum = `FLT(12, a_sum, $signed({a_sum[SW-2], a_sum[SW-2:0]}));
  end

  logic                 s2_v, s2_last, s2_nan, s2_pinf, s2_ninf;
  logic signed [SW-1:0] s2_sum;

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)   s2_v <= 1'b0;
    else if (adv) s2_v <= s1_v;

  always_ff @(posedge clk)
    if (adv) begin
      s2_last <= s1_last;
      s2_sum  <= a_sum;
      s2_nan  <= s1_nan;
      s2_pinf <= s1_pinf;
      s2_ninf <= s1_ninf;
    end

  // ---------------------------------------------------------------- stage 3
  // Rounding inside the loop turns the exact accumulator into a floating-point one:
  // the grid spans every reachable exponent, so keeping ACC_PREC significant bits is
  // numerically identical to an FP adder of that precision with round-to-nearest-even.
  function automatic logic signed [AW-1:0] round_acc(input logic signed [AW-1:0] v);
    logic          s;
    logic [AW-1:0] m, q, low, half;
    int            msb, k;
    s   = v[AW-1];
    m   = s ? -v : v;
    msb = -1;
    for (int i = 0; i < AW; i++) if (m[i]) msb = i;
    k = msb + 1 - ACC_PREC;
    if (ACC_PREC != 0 && k > 0) begin
      q    = m >> k;
      low  = m - (q << k);
      half = {{(AW-1){1'b0}}, 1'b1} << (k - 1);
      if (low > half || (low == half && q[0])) q = q + 1'b1;
      m    = q << k;
    end
    return s ? -m : m;
  endfunction

  logic signed [AW-1:0] acc, acc_base, acc_raw, acc_next;
  logic first, first_eff, after_last;
  logic st_nan, st_pinf, st_ninf, st_ovf;
  logic nx_nan, nx_pinf, nx_ninf, nx_ovf, step_ovf;

  always_comb begin
    first_eff = `FLT(15, first, first & ~after_last);
    acc_base  = first_eff ? '0 : acc;
    acc_raw   = acc_base + {{(AW-SW){s2_sum[SW-1]}}, s2_sum};
    acc_raw   = `FLT(14, acc_raw, $signed({{(AW-72){acc_raw[71]}}, acc_raw[71:0]}));
    acc_next  = (ACC_PREC == 0) ? acc_raw : round_acc(acc_raw);
    step_ovf  = (acc_base[AW-1] == s2_sum[SW-1]) && (acc_raw[AW-1] != acc_base[AW-1]);
    nx_nan    = `FLT(8, ((first & `FLT(9, 1'b1, 1'b0)) ? 1'b0 : st_nan) | s2_nan, s2_nan);
    nx_pinf   = ((first & `FLT(9, 1'b1, 1'b0)) ? 1'b0 : st_pinf) | s2_pinf;
    nx_ninf   = ((first & `FLT(9, 1'b1, 1'b0)) ? 1'b0 : st_ninf) | s2_ninf;
    nx_ovf    = `FLT(25, (first ? 1'b0 : st_ovf) | step_ovf, 1'b0);
  end

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      if (`FLT(23, 1'b1, 1'b0)) begin
        acc        <= '0;
        first      <= 1'b1;
        st_nan     <= 1'b0;
        st_pinf    <= 1'b0;
        st_ninf    <= 1'b0;
        st_ovf     <= 1'b0;
        after_last <= 1'b0;
      end
    end else if (adv | `FLT(21, 1'b0, 1'b1)) begin
      after_last <= s2_v & s2_last;
      if (s2_v) begin
        acc     <= acc_next;
        first   <= s2_last;
        st_nan  <= nx_nan;
        st_pinf <= nx_pinf;
        st_ninf <= nx_ninf;
        st_ovf  <= nx_ovf;
      end
    end

  logic                 s3_v, s3_nan, s3_inf, s3_infs, s3_ovf;
  logic signed [AW-1:0] s3_acc;

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)   s3_v <= 1'b0;
    else if (adv) s3_v <= s2_v & s2_last;

  always_ff @(posedge clk)
    if (adv) begin
      s3_acc  <= acc_next;
      s3_nan  <= nx_nan | `FLT(7, nx_pinf & nx_ninf, 1'b0);
      s3_inf  <= nx_pinf | nx_ninf;
      s3_infs <= nx_ninf & ~nx_pinf;
      s3_ovf  <= nx_ovf;
    end

  // ---------------------------------------------------------------- stage 4
  logic [AW-1:0] n_mag, s4_norm;
  logic [7:0]    n_lz, s4_lz;
  logic          s4_v, s4_sign, s4_nan, s4_inf, s4_infs, s4_ovf;

  always_comb begin
    n_mag = s3_acc[AW-1] ? `FLT(20, -s3_acc, ~s3_acc) : s3_acc;
    n_lz  = 8'(AW);
    for (int i = 0; i < AW; i++) if (n_mag[i]) n_lz = 8'(AW - 1 - i);
  end

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)   s4_v <= 1'b0;
    else if (adv) s4_v <= s3_v;

  always_ff @(posedge clk)
    if (adv) begin
      s4_norm <= n_mag << n_lz;
      s4_lz   <= n_lz;
      s4_sign <= s3_acc[AW-1];
      s4_nan  <= s3_nan;
      s4_inf  <= s3_inf;
      s4_infs <= s3_infs;
      s4_ovf  <= s3_ovf;
    end

  // ---------------------------------------------------------------- stage 5
  logic        r_g, r_s, r_up, r_special, r_zero;
  logic [7:0]  r_exp;
  logic [30:0] r_mag;
  logic [31:0] r_data;

  always_comb begin
    r_g       = s4_norm[AW-25];
    r_s       = `FLT(18, |s4_norm[AW-26:0], |s4_norm[AW-26:8]);
    r_up      = `FLT(16, `FLT(17, r_g & (r_s | s4_norm[AW-24]), 1'b0), r_g);
    r_exp     = 8'(AW + 94) - s4_lz;
    r_mag     = `FLT(19, {r_exp, s4_norm[AW-2 -: 23]} + {30'd0, r_up},
                         {r_exp, 23'(s4_norm[AW-2 -: 23] + {22'd0, r_up})});
    r_zero    = ~s4_norm[AW-1];
    r_special = s4_nan | s4_inf;
    if (s4_nan)      r_data = 32'h7FC0_0000;
    else if (s4_inf) r_data = {s4_infs, 31'h7F80_0000};
    else if (r_zero) r_data = 32'h0000_0000;
    else             r_data = {s4_sign, r_mag};
  end

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      out_valid    <= 1'b0;
      out_data     <= 32'd0;
      out_inexact  <= 1'b0;
      out_overflow <= 1'b0;
    end else if (adv | `FLT(22, 1'b0, s4_v)) begin
      out_valid    <= s4_v;
      out_data     <= r_data;
      out_inexact  <= ~r_special & ~r_zero & (r_g | r_s);
      out_overflow <= ~r_special & s4_ovf;
    end
endmodule
