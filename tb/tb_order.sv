// Does the answer depend on the order of the terms?  Same vectors, shuffled 16 ways,
// through three accumulators: exact, 24-bit (FP32-like) and 8-bit (BF16-like).
`timescale 1ns/1ps
module tb_order;
  `include "tb_core.svh"
  localparam int NMAX = 4096, PERMS = 16, TRIALS = 20;
  fp8_dot #(.LANES(4), .GUARD(15), .ACC_PREC(0)) dut (.*);
  wire v24, v8, r24, r8, i24, i8, o24, o8;
  wire [31:0] q24, q8;
  fp8_dot #(.LANES(4), .GUARD(15), .ACC_PREC(24)) dut_fp32 (.clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_ready(r24),
    .in_last(in_last), .in_fmt(in_fmt), .in_a(in_a), .in_b(in_b), .out_valid(v24), .out_ready(out_ready),
    .out_data(q24), .out_inexact(i24), .out_overflow(o24));
  fp8_dot #(.LANES(4), .GUARD(15), .ACC_PREC(8)) dut_bf16 (.clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_ready(r8),
    .in_last(in_last), .in_fmt(in_fmt), .in_a(in_a), .in_b(in_b), .out_valid(v8), .out_ready(out_ready),
    .out_data(q8), .out_inexact(i8), .out_overflow(o8));

  bit [7:0] va [NMAX], vb [NMAX];
  int idx [NMAX];
  bit [31:0] c0, c24, c8, h0 [PERMS], h24 [PERMS], h8 [PERMS];
  int got = 0, fd, viol = 0, guaranteed = 0, rows = 0;
  always @(posedge clk) if (out_valid && out_ready) begin c0 = out_data; c24 = q24; c8 = q8; got = got + 1; end

  function automatic real gauss();
    real u1, u2;
    u1 = ($itor($urandom_range(1000000, 1))) / 1000001.0;
    u2 = ($itor($urandom_range(1000000, 0))) / 1000001.0;
    return $sqrt(-2.0 * $ln(u1)) * $cos(6.283185307179586 * u2);
  endfunction
  function automatic real f32(input bit [31:0] x); return real'($bitstoshortreal(x)); endfunction
  function automatic int distinct(input bit [31:0] h [PERMS]);
    int n; bit seen;
    n = 0;
    for (int i = 0; i < PERMS; i++) begin
      seen = 0;
      for (int j = 0; j < i; j++) if (h[j] == h[i]) seen = 1;
      if (!seen) n++;
    end
    return n;
  endfunction

  task automatic experiment(input string name, input bit f, input real sigma, input int n);
    real peak, tot, ex, e24, e8, d, bound;
    int  j, t, g0, d0, d24, d8, wrong;
    bit [31:0] a, b, truth;
    bound = f ? 2.0**(-8) : 64.0;      // 2^24 * smallest product
    for (int tr = 0; tr < TRIALS; tr++) begin
      for (int i = 0; i < n; i++) begin va[i] = quantize(f, sigma*gauss()); vb[i] = quantize(f, sigma*gauss()); idx[i] = i; end
      peak = 0.0; e24 = 0.0; e8 = 0.0;
      for (int p = 0; p < PERMS; p++) begin
        if (p > 0) for (int i = n-1; i > 0; i--) begin j = $urandom_range(i, 0); t = idx[i]; idx[i] = idx[j]; idx[j] = t; end
        g0 = got;
        for (int i = 0; i < n; i += 4) begin
          for (int k = 0; k < 4; k++) begin a[8*k +: 8] = va[idx[i+k]]; b[8*k +: 8] = vb[idx[i+k]]; end
          send_beat(f, i + 4 >= n, a, b);
          if (i + 4 < n) begin
            tot = (real'(mdl.hi) + real'(mdl.lo) / TWO32);
            if (tot < 0.0) tot = -tot;
            if (tot > peak) peak = tot;
          end else truth = exp_q[exp_q.size()-1].data;
        end
        while (got == g0) @(posedge clk);
        h0[p] = c0; h24[p] = c24; h8[p] = c8;
        ex = f32(truth); if (ex < 0.0) ex = -ex;
        if (ex > peak) peak = ex;
        if (ex != 0.0) begin
          d = f32(c24) - f32(truth); if (d < 0.0) d = -d; if (d/ex > e24) e24 = d/ex;
          d = f32(c8)  - f32(truth); if (d < 0.0) d = -d; if (d/ex > e8)  e8  = d/ex;
        end
      end
      d0 = distinct(h0); d24 = distinct(h24); d8 = distinct(h8);
      wrong = 0;
      for (int p = 0; p < PERMS; p++) if (h24[p] != truth) wrong++;
      if (peak <= bound) begin guaranteed++; if (d24 != 1 || wrong != 0) viol++; end
      rows++;
      $fdisplay(fd, "%s,%s,%g,%0d,%0d,%0d,%0d,%0d,%0d,%e,%e,%e,%e", name, f ? "E5M2" : "E4M3", sigma, n, tr, d0, d24, d8, wrong, e24, e8, peak, f32(truth));
    end
    $display("%s %s sigma=%g n=%0d done", name, f ? "E5M2" : "E4M3", sigma, n);
  endtask

  int gx;
  initial begin
    init_tables(); mdl.clear();
    process::self().srandom(20261224);
    fd = $fopen("results/order.csv", "w");
    $fdisplay(fd, "experiment,format,sigma,n,trial,distinct_exact,distinct_fp32,distinct_bf16,fp32_wrong_of_16,max_relerr_fp32,max_relerr_bf16,peak_partial_sum,exact_result");
    do_reset();
    // 4096 ones: a pure stagnation test
    for (int i = 0; i < 1024; i++) send_beat(0, i == 1023, 32'h38383838, 32'h38383838);
    gx = got; while (got == gx) @(posedge clk);
    $display("STAGNATION sum of 4096 ones: exact=%0.1f fp32=%0.1f bf16=%0.1f", f32(c0), f32(c24), f32(c8));
    for (int l = 0; l < 4; l++) begin experiment("length", 0, 1.0, 64 << (2*l)); experiment("length", 1, 1.0, 64 << (2*l)); end
    experiment("scale", 0, 0.25, 1024); experiment("scale", 0, 0.5, 1024); experiment("scale", 0, 1.0, 1024);
    experiment("scale", 0, 1.5, 1024);  experiment("scale", 0, 2.0, 1024); experiment("scale", 0, 3.0, 1024);
    experiment("scale", 0, 4.0, 1024);  experiment("scale", 0, 8.0, 1024);
    experiment("scale", 1, 0.001, 1024); experiment("scale", 1, 0.004, 1024); experiment("scale", 1, 0.0156, 1024);
    experiment("scale", 1, 0.0625, 1024); experiment("scale", 1, 0.25, 1024); experiment("scale", 1, 1.0, 1024);
    $fclose(fd);
    $display("BOUND %0d of %0d vectors satisfied the 24-bit bound; %0d of those disagreed", guaranteed, rows, viol);
    $display("SUMMARY order: %0d beats, %0d exact results checked, %0d mismatches", beats_in, checked, errors);
    $finish;
  end
endmodule
