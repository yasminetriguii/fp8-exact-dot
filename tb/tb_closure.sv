// Two directed tests aimed at the faults the random profiles cannot reach, run against
// the fault-free RTL (row 0) and all 25 faults.
//   C1 long tie : 2^40 + 2^16 + 2^-32. The sum needs 73 bits, the guard bit is set, and the
//                 only sticky contribution is the least significant accumulator bit.
//   C2 overflow : 10,700 worst-case beats, one more than the accumulator can hold.
`timescale 1ns/1ps
module tb_closure;
  `include "tb_core.svh"
  fp8_dot #(.LANES(4), .GUARD(15), .ACC_PREC(0)) dut (.*);
  int fd, r1, r2;

  task automatic long_tie();
    for (int i = 0; i < 256; i++) send_beat(1, 0, 32'h78787878, 32'h78787878);
    send_beat(1, 1, 32'h0000015C, 32'h0000015C);
    if (exp_q[exp_q.size()-1].data !== 32'h53800001) note_error("model differs from hand value 53800001");
    drain();
  endtask
  task automatic overflow();
    for (int n = 0; n < 10700; n++) send_beat(1, n == 10699, {4{8'h7B}}, {4{8'h7B}});
    drain();
  endtask
  task automatic prep(input int f);
    fault_ctl::sel = 0; do_reset(); errors = 0; fault_ctl::sel = f;
  endtask

  initial begin
    init_tables(); mdl.clear(); max_print = 0;
    fd = $fopen("results/closure.csv", "w");
    $fdisplay(fd, "fault,long_tie_detects,overflow_detects");
    for (int f = 0; f <= fault_ctl::N_FAULTS; f++) begin
      prep(f); long_tie(); r1 = (errors != 0);
      prep(f); overflow(); r2 = (errors != 0);
      $fdisplay(fd, "%0d,%0d,%0d", f, r1, r2);
      $display("fault %2d  long_tie %s  overflow %s", f, r1 ? "DETECTED" : "-       ", r2 ? "DETECTED" : "-");
    end
    $fclose(fd);
    $finish;
  end
endmodule
