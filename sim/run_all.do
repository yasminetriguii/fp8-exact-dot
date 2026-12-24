# Full regression from a clean checkout:   vsim -c -do sim/run_all.do
# Each suite runs in its own simulator process and leaves results/<name>.log.
onerror {quit -f -code 1}
file mkdir results
foreach t {directed random order mutation closure} {
  echo "---- $t"
  if {[catch {exec vsim -c -l results/$t.log -do sim/$t.do} e]} {echo "note: $t returned a non-zero status"}
  set f [open results/$t.log]; set log [read $f]; close $f
  foreach l [split $log \n] {if {[regexp {SUMMARY|BOUND|STAGNATION|coverage|FAIL|Error} $l]} {echo $l}}
}
do sim/analyze.do
quit -f
