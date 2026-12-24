# vsim -c -do sim/order.do
onerror {quit -f -code 1}
do sim/build.do
vlog -quiet -sv $inc tb/tb_order.sv
vsim -quiet tb_order
run -all
quit -f
