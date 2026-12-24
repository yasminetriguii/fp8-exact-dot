// Simulation-only selector for the injected fault (0 = fault-free).
`timescale 1ns/1ps
package fault_ctl;
  int sel = 0;
  localparam int N_FAULTS = 25;
endpackage
