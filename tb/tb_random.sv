// Random regression on the fault-free RTL with hand-written functional coverage.
`timescale 1ns/1ps
module tb_random;
  `include "tb_core.svh"
  `include "stim.svh"
  fp8_dot #(.LANES(4), .GUARD(15), .ACC_PREC(0)) dut (.*);

  parameter int BEATS = 250000;   // per profile
  int cls_hits [2][6][6];
  int len_hits [5];
  int cur_len = 0;
  string cn [6] = '{"zero", "subnormal", "normal", "max", "inf", "nan"};
  string rn [6] = '{"exact", "down", "up", "tie_to_even_down", "tie_to_even_up", "carry_out"};
  int hit, nbins, fd, p0, c0, f0;
  function automatic int fin(); fin = 0; for (int i = 0; i < 6; i++) fin += rclass_hits[i]; endfunction

  function automatic int cls(input bit f, input bit [7:0] x);
    if (kind_tab[f][x] == K_NAN) return 5;
    if (kind_tab[f][x] == K_INF) return 4;
    if (x[6:0] == 0) return 0;
    if (x[6:0] == (f ? 7'h7B : 7'h7E)) return 3;
    if (f ? (x[6:2] == 0) : (x[6:3] == 0)) return 1;
    return 2;
  endfunction

  always @(posedge clk) if (rst_n && in_valid && in_ready) begin
    for (int i = 0; i < 4; i++) cls_hits[in_fmt][cls(in_fmt, in_a[8*i +: 8])][cls(in_fmt, in_b[8*i +: 8])]++;
    cur_len = cur_len + 1;
    if (in_last) begin
      len_hits[(cur_len == 1) ? 0 : (cur_len <= 4) ? 1 : (cur_len <= 16) ? 2 : (cur_len <= 42) ? 3 : 4]++;
      cur_len = 0;
    end
  end else if (!rst_n) cur_len = 0;

  initial begin
    init_tables(); mdl.clear();
    do_reset();
    for (int prof = 0; prof < 4; prof++) begin
      gap_pct = prof ? 25 : 0; stall_pct = prof ? 25 : 0;
      p0 = beats_in; c0 = pk_sent; f0 = fin();
      while (beats_in - p0 < BEATS) send_packet(prof);
      drain();
      $display("%-10s %0d beats, running totals: %0d results checked, %0d mismatches", prof_name[prof], beats_in - p0, checked, errors);
      $display("           finite results %0d of %0d (rest masked by NaN/Inf)", fin() - f0, pk_sent - c0);
    end
    fd = $fopen("results/coverage.csv", "w");
    $fdisplay(fd, "group,bin,hits");
    nbins = 0; hit = 0;
    for (int f = 0; f < 2; f++) for (int i = 0; i < 6; i++) for (int j = 0; j < 6; j++)
      if (f == 1 || (i != 4 && j != 4)) begin           // E4M3 has no infinities
        nbins++; if (cls_hits[f][i][j] > 0) hit++;
        $fdisplay(fd, "operand_cross,%s:%s x %s,%0d", f ? "E5M2" : "E4M3", cn[i], cn[j], cls_hits[f][i][j]);
      end
    $display("coverage operand_cross  %0d/%0d bins", hit, nbins);
    nbins = 0; hit = 0;
    for (int i = 0; i < 6; i++) begin nbins++; if (rclass_hits[i] > 0) hit++; $fdisplay(fd, "rounding,%s,%0d", rn[i], rclass_hits[i]); end
    $display("coverage rounding       %0d/%0d bins", hit, nbins);
    nbins = 0; hit = 0;
    for (int i = 0; i < 5; i++) begin nbins++; if (len_hits[i] > 0) hit++; $fdisplay(fd, "packet_beats,%s,%0d", (i==0) ? "1" : (i==1) ? "2-4" : (i==2) ? "5-16" : (i==3) ? "17-42" : "43-64", len_hits[i]); end
    $display("coverage packet_beats   %0d/%0d bins", hit, nbins);
    $fclose(fd);
    $display("SUMMARY random: %0d beats, %0d results checked, %0d mismatches, %0d stalled cycles, %0d protocol errors",
             beats_in, checked, errors, stall_cycles, proto_err);
    $finish;
  end
endmodule
