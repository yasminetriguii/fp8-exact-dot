# Run in the GUI, after sim/mutation.do has built work_mut:   do sim/wave.do
onbreak {resume}
vlog -quiet -sv -work work_mut +incdir+rtl+tb tb/tb_wave.sv
vsim -quiet work_mut.tb_wave
view wave
delete wave *
add wave -divider {scenario}
add wave -label phase -radix unsigned /tb_wave/phase
add wave -label clk /tb_wave/clk
add wave -label rst_n /tb_wave/rst_n
add wave -divider {input beats}
add wave -label in_valid /tb_wave/in_valid
add wave -label in_ready /tb_wave/in_ready
add wave -label in_last /tb_wave/in_last
add wave -label in_a -radix hexadecimal /tb_wave/in_a
add wave -divider {accumulator}
add wave -label s2_valid /tb_wave/dut/s2_v
add wave -label adv /tb_wave/dut/adv
add wave -label first /tb_wave/dut/first
add wave -label {acc (LSB = 2^-32)} -radix hexadecimal /tb_wave/dut/acc
add wave -divider {result}
add wave -label out_valid /tb_wave/out_valid
add wave -label out_ready /tb_wave/out_ready
add wave -label out_data -radix hexadecimal /tb_wave/out_data
add wave -label result /tb_wave/result
add wave -label expected /tb_wave/expected
add wave -label mismatch /tb_wave/mismatch
configure wave -namecolwidth 150 -valuecolwidth 120 -timelineunits ns
run -all
wave zoom full
