// Short, readable scenario for the Wave window. The same two packets are sent twice:
//   phase 0: fault-free RTL        phase 1: fault 21, accumulator not gated by the stall
// Packet A: 57344^2, then 2^-32, then -57344^2      -> exactly 2^-32 survives
// Packet B: eight beats of 1.0*1.0                  -> 8.0
// The consumer refuses packet A's result for five cycles, so packet B stalls mid-sum.
`timescale 1ns/1ps
module tb_wave;
  logic clk = 0, rst_n = 0, in_valid = 0, in_last = 0, in_fmt = 1, out_ready = 0;
  logic [31:0] in_a = 0, in_b = 0;
  wire in_ready, out_valid, out_inexact, out_overflow;
  wire [31:0] out_data;
  shortreal result = 0.0, expected = 0.0;
  logic mismatch = 0;
  int phase = 0, n_res = 0, hold = 0;
  always #5 clk = ~clk;
  fp8_dot dut (.*);

  task automatic beat(input logic [31:0] a, input logic [31:0] b, input logic last);
    in_valid <= 1; in_a <= a; in_b <= b; in_last <= last;
    do @(posedge clk); while (!in_ready);
    in_valid <= 0;
  endtask

  always @(posedge clk)
    if (!rst_n) begin hold <= 0; out_ready <= 0; end
    else if (out_valid && !out_ready) begin hold <= hold + 1; out_ready <= (hold >= 4); end

  always @(posedge clk) if (rst_n && out_valid && out_ready) begin
    result   = $bitstoshortreal(out_data);
    expected = (n_res % 2 == 0) ? 2.3283064365386963e-10 : 8.0;
    mismatch <= (result != expected);
    $display("phase %0d packet %s: got %g expected %g  %s", phase, (n_res % 2) ? "B" : "A", result, expected,
             (result != expected) ? "MISMATCH" : "ok");
    n_res = n_res + 1;
  end

  initial begin
    for (int p = 0; p < 2; p++) begin
      fault_ctl::sel = 0; rst_n <= 0;
      repeat (2) @(posedge clk);
      rst_n <= 1; phase = p; fault_ctl::sel = p ? 21 : 0;
      @(posedge clk);
      beat(32'h0000007B, 32'h0000007B, 0);
      beat(32'h00000001, 32'h00000001, 0);
      beat(32'h000000FB, 32'h0000007B, 1);
      for (int i = 0; i < 8; i++) beat(32'h0000003C, 32'h0000003C, i == 7);
      repeat (12) @(posedge clk);
    end
    $display("wave scenario finished");
    $stop;
  end
endmodule
