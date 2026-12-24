# Development log

All work took place on 24 December 2026 in the uOLabs+ session, in the order below. Screenshots are in `docs/screenshots/`.

## 1. Tool check

ModelSim ALTERA STARTER EDITION 10.1d (build 2012.11, Nov 2 2012) starts from the portal. Its default folder is read-only, so the project lives on the persistent H: drive.

Before choosing a verification approach I compiled four small modules in `sim/probe/`. `$urandom`, queues, 128-bit integers and real math functions work. Concurrent assertions compile but are ignored ("supported only in Questasim"). The covergroup module fails to load with a licence message that also names `randomize`. The log is in `results/probe.log`.

Decision: procedural protocol checks, hand-written coverage bins, and generators built on `$urandom`.

## 2. Choosing the problem

The OFP8 specification leaves arithmetic out of scope, and recent work on MX formats reports that there is no reference implementation to compare hardware against. That made the accumulator the interesting part. The FP8 range is small enough that an exact accumulator is only 80 bits wide, so exactness can be compared directly with rounding.

Range worked out before writing RTL: products are multiples of 2^-32, the largest is 49 * 2^58 of those units, and 15 guard bits hold 10,699 worst-case beats.

Alternatives considered: an FP32 accumulator as the main design (rejected because its answer depends on order, which is the thing being studied), and separate accumulators for E4M3 and E5M2 (rejected to keep one datapath and one set of tests).

## 3. RTL and directed suite

Five-stage pipeline with one global stall. Fault hooks are macros that reduce to the correct expression unless `FP8_FAULTS` is defined, so the faulty and correct designs share one source.

The first run of the directed suite passed 26 of 26, including the 10,699 and 10,700 beat limits. A clean first run does not show that the bench can fail, which is the reason for step 5.

## 4. Random regression

First compile failed: `bins` is a reserved word and I had used it as a variable name. Renamed to `nbins`. The next run finished one million beats with no mismatch and all 72 bins hit.

## 5. Order experiment and fault campaign

The 8-bit accumulator stopped at 1024 when adding 4,096 ones. At 1024 the spacing between representable values is 8, each beat adds 4, and the tie rounds back to 1024 every time.

The fault campaign gave two surprises.

* Uniform random stimulus missed seven faults completely. More than half its packets ended in NaN or infinity and hid the arithmetic.
* Rationing special values fixed that and broke detection of the special-value faults. The structured profile puts them back on purpose.

Faults 18 and 25 survived every random run. Fault 25 (overflow flag stuck at zero) was expected, since random packets are far shorter than 10,700 beats. Fault 18 (sticky bit ignores the lowest 8 bits) was not expected. Those bits are only non-zero after normalization when the sum reaches 2^72 grid units, which needs 84 worst-case beats, and my longest packet was 64.

Fix: `tb_closure.sv` with a 257-beat rounding tie and an overflow test. Together they catch both faults. The tie was also added to the directed suite as D27.

## 6. Synthesis

First attempt left the register column empty because the Quartus report calls the row "Total registers*". Fixed and rerun.

The accumulators that round inside the loop came out at about twice the logic and a third of the clock rate. They are numerical models on the 80-bit grid and were never meant as efficient adders, so the README and report say this next to the numbers.

## 7. Two mistakes in my own reporting

* The random regression printed "finite results 29090 of 28640". The numerator counted packets sent and the denominator counted results received, and a mid-packet reset discards results still in the pipeline. Both now count packets sent. With the fix, 41.0% of uniform packets are finite against 41.2% predicted.
* `analyze.do` used a global array called `P`, which overwrote a variable used by other scripts in the same console. Renamed.

## 8. Waveforms and full rerun

`tb_wave.sv` sends the same two packets through the correct design and through fault 21. The correct accumulator holds for five stalled cycles and the packet sums to 8. The faulty one keeps adding and gives 13.

`run_all.do` then ran every suite from the beginning. It took about 15 minutes, and `mutation.csv`, `order.csv`, `coverage.csv` and `closure.csv` came out identical to the first run, character for character.
