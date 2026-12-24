// Testbench qualification: switch on one RTL fault at a time and count accepted beats
// until the scoreboard or a protocol check first complains.
`timescale 1ns/1ps
module tb_mutation;
  `include "tb_core.svh"
  `include "stim.svh"
  fp8_dot #(.LANES(4), .GUARD(15), .ACC_PREC(0)) dut (.*);

  parameter int BUDGET = 20000;   // beats per run
  parameter int SEEDS  = 20;
  int fd, killed, false_alarms = 0, det;

  task automatic one_run(input int fault, input int prof, input int seed);
    fault_ctl::sel = 0;
    gap_pct = 0; stall_pct = 0;
    do_reset();
    process::self().srandom(100000*prof + 1000*fault + seed + 1);
    errors = 0; proto_err = 0; first_err_beat = -1; beats_in = 0;
    fault_ctl::sel = fault;
    if (prof > 0) begin gap_pct = 25; stall_pct = 25; end
    while (beats_in < BUDGET && errors == 0) send_packet(prof);
    if (errors == 0) drain();
    det = (errors != 0);
    $fdisplay(fd, "%0d,%s,%0d,%0d,%0d,%0d", fault, prof_name[prof], seed, det, det ? first_err_beat : beats_in, proto_err != 0);
    killed += det;
    if (fault == 0) false_alarms += det;
    fault_ctl::sel = 0;
    exp_q.delete();
  endtask

  initial begin
    init_tables(); mdl.clear(); max_print = 0;
    fd = $fopen("results/mutation.csv", "w");
    $fdisplay(fd, "fault,profile,seed,detected,beats,protocol_check");
    for (int fault = 0; fault <= fault_ctl::N_FAULTS; fault++) begin
      for (int prof = 0; prof < 4; prof++) begin
        killed = 0;
        for (int s = 0; s < SEEDS; s++) one_run(fault, prof, s);
        $display("fault %2d  %-10s detected %0d/%0d", fault, prof_name[prof], killed, SEEDS);
      end
    end
    $fclose(fd);
    $display("SUMMARY mutation: false alarms on fault-free RTL = %0d", false_alarms);
    $finish;
  end
endmodule
