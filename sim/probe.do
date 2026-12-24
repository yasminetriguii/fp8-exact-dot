# Which SystemVerilog features does this simulator edition support?
# vsim -c -do sim/probe.do
onbreak {resume}
onerror {resume}
if {![file exists work_probe]} {vlib work_probe}
foreach t {p_base p_sva p_cov p_rand} {
  echo "==== $t"
  if {[catch {vlog -quiet -sv -work work_probe sim/probe/$t.sv} e]} {echo "compile failed"; continue}
  if {[catch {vsim -quiet -onfinish stop work_probe.$t} e]} {echo "load failed"; continue}
  run 200ns
  quit -sim
}
echo "==== done"
quit -f
