// Combinational decode of one OCP FP8 operand.
//   fmt = 0 : E4M3 (bias 7, no infinities, NaN = S.1111.111)
//   fmt = 1 : E5M2 (bias 15, IEEE-style infinities and NaNs)
// Finite value = (-1)^sign * sig * 2^(exp - 10)   for E4M3
//              = (-1)^sign * sig * 2^(exp - 17)   for E5M2
`timescale 1ns/1ps
`include "fault_hooks.svh"
module fp8_decode (
  input  logic       fmt,
  input  logic [7:0] x,
  output logic       sign,
  output logic [3:0] sig,
  output logic [4:0] exp,
  output logic       is_nan,
  output logic       is_inf,
  output logic       is_zero
);
  logic [4:0] e_raw;
  logic       hid;

  always_comb begin
    sign    = x[7];
    is_zero = (x[6:0] == 7'd0);
    if (fmt) begin
      e_raw  = x[6:2];
      is_nan = (&x[6:2]) && (x[1:0] != 2'd0);
      is_inf = `FLT(5, (&x[6:2]) && (x[1:0] == 2'd0), 1'b0);
    end else begin
      e_raw  = {1'b0, x[6:3]};
      is_nan = `FLT(3, `FLT(4, &x[6:0], &x[6:3]), (&x[6:0]) & ~x[7]);
      is_inf = 1'b0;
    end
    // Subnormals share the exponent of the smallest normal and drop the hidden bit.
    hid = `FLT(2, |e_raw, 1'b1);
    exp = `FLT(1, ((|e_raw) ? e_raw : 5'd1), e_raw);
    if (is_nan || is_inf) sig = 4'd0;
    else if (fmt)         sig = {1'b0, hid, x[1:0]};
    else                  sig = {hid, x[2:0]};
  end
endmodule
