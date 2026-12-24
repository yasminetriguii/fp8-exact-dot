# vsim -c -do sim/closure.do      (after sim/mutation.do, which builds work_mut)
onerror {quit -f -code 1}
vlog -quiet -sv -work work_mut +incdir+rtl+tb tb/tb_closure.sv
vsim -quiet work_mut.tb_closure
run -all
quit -f
