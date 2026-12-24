# Compile everything into ./work.  Usage from a .do file:  do sim/build.do
if {![file exists work]} {vlib work}
set inc "+incdir+rtl+tb"
vlog -quiet -sv -lint -suppress 2583 $inc rtl/fp8_decode.sv rtl/fp8_dot.sv
vlog -quiet -sv $inc rtl/fault_ctl.sv tb/fp8_ref_pkg.sv
