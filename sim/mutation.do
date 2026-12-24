# vsim -c -do sim/mutation.do      (separate library: the RTL is compiled with FP8_FAULTS)
onerror {quit -f -code 1}
if {![file exists work_mut]} {vlib work_mut}
set inc "+incdir+rtl+tb"
vlog -quiet -sv -work work_mut $inc rtl/fault_ctl.sv tb/fp8_ref_pkg.sv
vlog -quiet -sv -work work_mut $inc +define+FP8_FAULTS rtl/fp8_decode.sv rtl/fp8_dot.sv
vlog -quiet -sv -work work_mut $inc tb/tb_mutation.sv
vsim -quiet work_mut.tb_mutation
run -all
quit -f
