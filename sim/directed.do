# vsim -c -do sim/directed.do
onerror {quit -f -code 1}
do sim/build.do
vlog -quiet -sv $inc tb/tb_directed.sv
vsim -quiet tb_directed
run -all
quit -f
