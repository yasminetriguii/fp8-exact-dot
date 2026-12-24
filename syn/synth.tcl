# quartus_sh -t syn/synth.tcl      (Quartus II 13.0sp1, run from the repository root)
# Full compile (map, fit, timing) of the fault-free RTL in several configurations.
# All I/O except the clock is virtual, so Fmax reflects register-to-register paths only.
load_package flow
load_package report
set root [pwd]
set out  [open results/synthesis.csv w]
puts $out "guard,acc_prec,device,logic_elements,registers,mult9,fmax_mhz_slow85c"
set dev EP4CE30F23C6
foreach cfg {{7 0} {15 0} {23 0} {15 24} {15 8}} {
  foreach {guard prec} $cfg break
  set n [format "dot_g%d_p%d" $guard $prec]
  set d [file join $env(TEMP) fp8syn $n]
  file mkdir $d
  cd $d
  project_new $n -overwrite
  set_global_assignment -name FAMILY "Cyclone IV E"
  set_global_assignment -name DEVICE $dev
  set_global_assignment -name TOP_LEVEL_ENTITY fp8_dot
  set_global_assignment -name SEARCH_PATH [file join $root rtl]
  set_global_assignment -name SYSTEMVERILOG_FILE [file join $root rtl fp8_decode.sv]
  set_global_assignment -name SYSTEMVERILOG_FILE [file join $root rtl fp8_dot.sv]
  set s [open clk.sdc w]; puts $s "create_clock -name clk -period 5.0 \[get_ports clk\]"; close $s
  set_global_assignment -name SDC_FILE clk.sdc
  set_parameter -name GUARD $guard
  set_parameter -name ACC_PREC $prec
  foreach p {rst_n in_valid in_ready in_last in_fmt in_a in_b out_valid out_ready out_data out_inexact out_overflow} {
    set_instance_assignment -name VIRTUAL_PIN ON -to $p
    set_instance_assignment -name VIRTUAL_PIN ON -to "$p\[*\]"
  }
  export_assignments
  if {[catch {execute_flow -compile} e]} { puts "FLOW-ERR $n $e"; project_close; cd $root; continue }
  load_report
  set le  [get_fitter_resource_usage -resource "Total logic elements"]
  set rg  [get_fitter_resource_usage -resource "Total registers*"]
  set mu  [get_fitter_resource_usage -resource "Embedded Multiplier 9-bit elements"]
  set fm  "NA"
  foreach pn [get_report_panel_names] {
    if {[string match "*Slow 1200mV 85C Model Fmax Summary" $pn]} { set fm [get_report_panel_data -name $pn -row 1 -col 0] }
  }
  puts "SYNTH guard=$guard prec=$prec LE=<$le> REG=<$rg> MULT=<$mu> FMAX=<$fm>"
  puts $out "$guard,$prec,$dev,[string map {, {}} [lindex $le 0]],[string map {, {}} [lindex $rg 0]],[string map {, {}} [lindex $mu 0]],[lindex $fm 0]"
  flush $out
  unload_report
  project_close
  cd $root
}
close $out
