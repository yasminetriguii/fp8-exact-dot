# vsim -c -do sim/random.do
onerror {quit -f -code 1}
do sim/build.do
vlog -quiet -sv $inc tb/tb_random.sv
vsim -quiet tb_random
run -all
quit -f
