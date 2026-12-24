// Fault-injection hook used by the testbench-qualification campaign.
// Without FP8_FAULTS defined, FLT(id,good,bad) is exactly (good), so the
// synthesizable design contains no trace of the mutants.
`ifndef FAULT_HOOKS_SVH
`define FAULT_HOOKS_SVH
`ifdef FP8_FAULTS
`define FLT(id, good, bad) ((fault_ctl::sel == (id)) ? (bad) : (good))
`else
`define FLT(id, good, bad) (good)
`endif
`endif
