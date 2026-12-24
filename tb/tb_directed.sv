// Directed suite: hand-derived constants, exhaustive products, range limit, reset, stalls.
`timescale 1ns/1ps
module tb_directed;
  `include "tb_core.svh"
  fp8_dot #(.LANES(4), .GUARD(15), .ACC_PREC(0)) dut (.*);

  int t_err, n_pass = 0, n_fail = 0;
  task automatic verdict(input string id, input string what);
    drain();
    if (errors == t_err) begin n_pass++; $display("PASS %-5s %s", id, what); end
    else begin n_fail++; $display("FAIL %-5s %s", id, what); end
    t_err = errors;
  endtask

  // golden check: constant worked out by hand, compared with both DUT and model
  task automatic golden(input string id, input bit f, input bit [31:0] a, input bit [31:0] b,
                        input bit [31:0] want, input string what);
    int n;
    send_beat(f, 1, a, b);
    n = exp_q.size();
    if (exp_q[n-1].data !== want) note_error($sformatf("model %h differs from hand value %h", exp_q[n-1].data, want));
    exp_q[n-1].data = want;
    verdict(id, what);
  endtask

  int t0, lat, bad_sr;
  real p;
  bit [7:0] xa, xb;

  initial begin
    init_tables(); mdl.clear();
    t_err = 0;
    do_reset();
    verdict("D01", "reset leaves output idle");

    // latency
    in_valid <= 1; in_last <= 1; in_fmt <= 1; in_a <= 32'h3C; in_b <= 32'h3C;
    @(posedge clk); in_valid <= 0; t0 = cycle;
    mdl.add(1, 8'h3C, 8'h3C); mdl.end_beat();
    begin exp_t e; int rc; mdl.result(e.data, e.inexact, e.ovf, rc); e.cmp_data = 1; exp_q.push_back(e); mdl.clear(); end
    while (!out_valid) @(posedge clk);
    lat = cycle - t0;
    $display("INFO  latency from accepted last beat to sampled result = %0d cycles", lat);
    verdict("D02", "1.0 * 1.0 through the pipeline");

    golden("D03", 0, 32'h0000_0038, 32'h0000_0038, 32'h3F80_0000, "E4M3 1*1 = 1");
    golden("D04", 0, 32'h7E7E_7E7E, 32'h7E7E_7E7E, 32'h4944_0000, "E4M3 4*448^2 = 802816");
    golden("D05", 0, 32'h0000_0001, 32'h0000_0001, 32'h3680_0000, "E4M3 smallest subnormal squared = 2^-18");
    golden("D06", 0, 32'h0000_0078, 32'h0000_0038, 32'h4380_0000, "E4M3 code 0x78 is 256, not infinity");
    golden("D07", 1, 32'h0000_0001, 32'h0000_0001, 32'h2F80_0000, "E5M2 smallest subnormal squared = 2^-32");
    golden("D08", 1, 32'h0000_007B, 32'h0000_007B, 32'h4F44_0000, "E5M2 57344^2");
    golden("D09", 1, 32'h00FB_017B, 32'h007B_017B, 32'h2F80_0000, "big + tiny - big keeps the tiny term");
    golden("D10", 1, 32'h0000_0C3C, 32'h0000_0C3C, 32'h3F80_0000, "1 + 2^-24 ties to even (down)");
    golden("D11", 1, 32'h000C_0C3C, 32'h000C_103C, 32'h3F80_0002, "1 + 2^-23 + 2^-24 ties to even (up)");
    golden("D12", 1, 32'h0001_0C3C, 32'h0001_0C3C, 32'h3F80_0001, "sticky bit 2^-32 breaks the tie");
    golden("D13", 1, 32'h0000_8C3C, 32'h0000_0C40, 32'h4000_0000, "2 - 2^-24 rounds up with carry to 2");
    golden("D14", 0, 32'h0000_00FF, 32'h0000_0038, 32'h7FC0_0000, "E4M3 negative NaN code");
    golden("D15", 1, 32'h0000_007C, 32'h0000_003C, 32'h7F80_0000, "+inf propagates");
    golden("D16", 1, 32'h0000_00FC, 32'h0000_003C, 32'hFF80_0000, "-inf propagates");
    golden("D17", 1, 32'h0000_007C, 32'h0000_0000, 32'h7FC0_0000, "inf * 0 = NaN");
    golden("D18", 1, 32'h0000_FC7C, 32'h0000_3C3C, 32'h7FC0_0000, "inf - inf = NaN");
    golden("D19", 1, 32'h0000_0080, 32'h0000_003C, 32'h0000_0000, "-0 * 1 returns +0");
    golden("D20", 1, 32'h0000_00BC, 32'h0000_003C, 32'hBF80_0000, "-1 * 1 = -1");

    // exhaustive single products in every lane, with an extra shortreal cross-check
    bad_sr = 0;
    for (int f = 0; f < 2; f++) for (int ln = 0; ln < 4; ln++)
      for (int i = 0; i < 65536; i++) begin
        xa = i[15:8]; xb = i[7:0];
        send_beat(f[0], 1, {24'd0, xa} << (8*ln), {24'd0, xb} << (8*ln));
        if (ln == 0 && kind_tab[f][xa] == K_FIN && kind_tab[f][xb] == K_FIN) begin
          p = val_tab[f][xa] * val_tab[f][xb];
          if (p != 0.0 && $shortrealtobits(shortreal'(p)) !== exp_q[exp_q.size()-1].data) bad_sr++;
        end
      end
    if (bad_sr != 0) note_error($sformatf("%0d shortreal disagreements", bad_sr));
    verdict("D21", "all 65,536 operand pairs x 2 formats x 4 lanes");

    // accumulator range: |sum| < 2^79 grid units allows floor(2^21/(49*4)) = 10699 worst-case beats
    for (int n = 0; n < 10699; n++) send_beat(1, n == 10698, {4{8'h7B}}, {4{8'h7B}});
    if (exp_q[exp_q.size()-1].ovf) note_error("model flags overflow at 10699 beats");
    verdict("D22", "10,699 worst-case beats fit, no overflow flag");
    for (int n = 0; n < 10700; n++) send_beat(1, n == 10699, {4{8'h7B}}, {4{8'h7B}});
    if (!exp_q[exp_q.size()-1].ovf) note_error("model misses overflow at 10700 beats");
    verdict("D23", "10,700 worst-case beats raise overflow");
    for (int n = 0; n < 10700; n++) send_beat(1, n == 10699, {4{8'hFB}}, {4{8'h7B}});
    verdict("D24", "negative direction overflows at 10,700 beats");

    // reset in the middle of a packet must not leak into the next one
    send_beat(1, 0, {4{8'h7B}}, {4{8'h7B}});
    send_beat(1, 0, 32'h0000_007C, 32'h0000_003C);
    repeat (3) @(posedge clk);
    do_reset();
    send_beat(1, 1, 32'h3C, 32'h3C);
    verdict("D25", "mid-packet reset clears sum and special-value state");

    // heavy back-pressure, back-to-back packets with alternating formats
    stall_pct = 70;
    for (int n = 0; n < 400; n++) send_beat(n[0], n % 3 == 2, $urandom & 32'h7777_7777, $urandom & 32'h7777_7777);
    verdict("D26", "alternating formats under 70% back-pressure");
    stall_pct = 0;

    for (int n = 0; n < 256; n++) send_beat(1, 0, 32'h78787878, 32'h78787878);
    golden("D27", 1, 32'h0000_015C, 32'h0000_015C, 32'h5380_0001, "2^40 + 2^16 + 2^-32: sticky from accumulator bit 0");

    $display("SUMMARY directed: %0d passed, %0d failed, %0d results checked, %0d beats, %0d stalled cycles, %0d protocol errors",
             n_pass, n_fail, checked, beats_in, stall_cycles, proto_err);
    $finish;
  end
endmodule
