# do sim/analyze.do      Turns the raw CSV files into summary tables (plain Tcl, no packages).
# Detection is treated as a geometric process: with censored runs the maximum-likelihood
# hazard is detections / total beats; zero detections give the 95% bound 3 / total beats.
proc rd {fn} { set f [open $fn]; set L [split [string trim [read $f]] \n]; close $f; return [lrange $L 1 end] }
proc med {v} { set s [lsort -real $v]; set n [llength $s]; if {$n % 2} {return [lindex $s [expr {$n/2}]]}; return [expr {([lindex $s [expr {$n/2-1}]]+[lindex $s [expr {$n/2}]])/2.0}] }
foreach z {K B PC N T G} {catch {unset $z}}
set profs {uniform handshake rationed structured}
foreach l [rd results/mutation.csv] {
  foreach {f p s d b pc} [split $l ,] break
  if {![info exists N($f,$p)]} {set N($f,$p) 0; set K($f,$p) 0; set B($f,$p) {}; set PC($f,$p) 0}
  incr N($f,$p); incr K($f,$p) $d; incr PC($f,$p) $pc; lappend B($f,$p) [expr {$d ? $b : 1.0e9}]; lappend T($f,$p) $b
}
set o [open results/mutation_summary.csv w]
puts $o "fault,profile,runs,detected,median_beats,hazard_per_beat,hazard_is_upper_bound,beats_for_99pct"
foreach p $profs {set any($p) 0; set all($p) 0}
for {set f 0} {$f <= 25} {incr f} {
  set row [format "%2d" $f]
  foreach p $profs {
    set tot 0; foreach b $T($f,$p) {set tot [expr {$tot + double($b)}]}
    set k $K($f,$p); set n $N($f,$p); set m [med $B($f,$p)]
    set h [expr {$k ? $k/$tot : 3.0/$tot}]
    puts $o "$f,$p,$n,$k,[expr {$m > 1e8 ? {>budget} : $m}],[format %.3e $h],[expr {$k == 0}],[format %.0f [expr {log(100.0)/$h}]]"
    append row [format "  %3d/%-3d %8s" $k $n [expr {$m > 1e8 ? "-" : [format %.0f $m]}]]
    if {$f > 0 && $k > 0} {incr any($p)}; if {$f > 0 && $k == $n} {incr all($p)}
  }
  puts $row
}
close $o
foreach p $profs {puts "PROFILE $p: faults detected at least once $any($p)/25, in every run $all($p)/25"}
set order_keys {}
foreach l [rd results/order.csv] {
  foreach {e fm sg n tr d0 d24 d8 wr e24 e8 pk ex} [split $l ,] break
  set k "$e,$fm,$sg,$n"; if {![info exists G($k)]} {lappend order_keys $k}
  lappend G($k) [list $d0 $d24 $d8 $wr $e24 $e8 $pk]
}
set o [open results/order_summary.csv w]
puts $o "experiment,format,sigma,n,vectors,max_distinct_exact,vectors_fp32_order_dependent,mean_distinct_fp32,fp32_results_wrong_pct,mean_distinct_bf16,median_max_relerr_fp32,median_max_relerr_bf16,median_peak"
foreach k $order_keys {
  set n 0; set m0 0; set od 0; set s24 0; set s8 0; set w 0; set a {}; set b {}; set c {}
  foreach r $G($k) { foreach {d0 d24 d8 wr e24 e8 pk} $r break
    incr n; if {$d0 > $m0} {set m0 $d0}; if {$d24 > 1} {incr od}; incr s24 $d24; incr s8 $d8; incr w $wr; lappend a $e24; lappend b $e8; lappend c $pk }
  set line "$k,$n,$m0,$od,[format %.2f [expr {$s24/double($n)}]],[format %.1f [expr {100.0*$w/(16.0*$n)}]],[format %.2f [expr {$s8/double($n)}]],[format %.2e [med $a]],[format %.2e [med $b]],[format %.3g [med $c]]"
  puts $o $line; puts $line
}
close $o
