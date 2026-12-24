# fp8-exact-dot

An FP8 dot-product unit in SystemVerilog that adds up products exactly and rounds once, plus a measurement of how good its own testbench is at finding bugs. Built and simulated in ModelSim-Altera 10.1d, synthesized with Quartus II 13.0sp1.

![Pipeline](docs/figures/architecture.png)

## The problem

AI accelerators spend most of their time on dot products, and 8-bit floating point (FP8) is now a common input format. The OCP FP8 specification defines the numbers but leaves arithmetic out of scope [1]. The width of the running total, when it is rounded and the order in which terms are added are all left to the chip designer. Because rounding is not associative, two correct chips can return different answers for the same inputs, and one chip can return different answers when the work is split differently.

This project asks two questions:

1. How often does the answer really depend on order, and can that be predicted from the number format alone?
2. If the unit has a bug, how many test vectors does it take to notice?

## Results

All numbers below come from simulation or from the Quartus II fitter and timing reports. Nothing here was measured on silicon.

**Order dependence.** 440 random vectors were each summed in 16 different orders by three accumulators.

| Accumulator | Vectors with more than one answer | Sum of 4,096 ones |
|---|---|---|
| Exact, 80-bit fixed point | 0 of 440 | 4096 |
| Rounded to 24 bits every beat (FP32-like) | 63 of 440 | 4096 |
| Rounded to 8 bits every beat (BF16-like) | mean of 5.6 to 12.6 distinct answers per 16 orders | **1024** |

![Order dependence](docs/figures/order_dependence.png)

A 24-bit accumulator is guaranteed to be exact while every partial sum stays below 2^24 times the smallest possible product. That is 64 for E4M3 and 2^-8 for E5M2. 152 vectors met the condition and none of them disagreed. For E4M3 the limit is tight: the first order-dependent vector had a peak partial sum of 67.1.

**Testbench quality.** 25 realistic faults were switched on one at a time and attacked by four stimulus profiles, 20 seeds each, up to 20,000 beats per run.

| Profile | Faults found at least once | Found in all 20 runs |
|---|---|---|
| Uniform random bytes | 18 of 25 | 16 of 25 |
| + input gaps, back-pressure, resets | 21 of 25 | 19 of 25 |
| + NaN and infinity rationed | 19 of 25 | 15 of 25 |
| + structured packets | 23 of 25 | 21 of 25 |
| + two directed tests written for the survivors | **25 of 25** | |

![Detection](docs/figures/fault_detection.png)

* With uniform bytes only 41.0% of packets had a finite result (41.2% predicted). The other 59% never exercised the arithmetic.
* Removing NaN and infinity to fix that made four special-value faults harder to find and two impossible to find. No single random profile was best everywhere.
* Fault 18 survived all 80 random runs. It only matters once the sum passes 2^72 grid units, which takes at least 84 worst-case beats, and the random packets stopped at 64. The gap was in the stimulus, and a 257-beat directed test closes it.

**The design itself.** 27 of 27 directed tests pass, including every pair of FP8 operands in both formats and all four lanes (524,288 products). One million random beats gave 109,982 results with no mismatch. Latency is 5 cycles and throughput is one 4-element beat per cycle.

**Cost on a Cyclone IV E (EP4CE30F23C6, slow 85 C model).**

| Accumulator | Logic elements | Registers | Fmax |
|---|---|---|---|
| Exact, 72 bits (GUARD = 7) | 2,331 | 412 | 76.6 MHz |
| Exact, 80 bits (GUARD = 15) | 2,418 | 436 | 74.4 MHz |
| Exact, 88 bits (GUARD = 23) | 2,544 | 460 | 67.8 MHz |
| Rounded in the loop, 24 bits | 5,026 | 436 | 23.9 MHz |
| Rounded in the loop, 8 bits | 5,034 | 436 | 23.5 MHz |

The last two rows are the reference models used for the order experiment. They round on the 80-bit grid and match a floating-point accumulator number for number, but they are not optimized FP32 or BF16 adders, so they do not show what a real one would cost.

## Repository layout

| Path | Contents |
|---|---|
| `rtl/` | `fp8_decode.sv`, `fp8_dot.sv`, and the fault hooks that vanish unless `FP8_FAULTS` is defined |
| `tb/` | Reference model, shared bench, stimulus profiles, and one testbench per experiment |
| `sim/` | ModelSim `.do` scripts, including `run_all.do` and `wave.do` |
| `syn/` | Quartus II synthesis script |
| `results/` | Logs and CSV files written by the scripts |
| `docs/` | Technical report, verification plan, data dictionary, figures, screenshots |

Start with the [technical report](docs/fp8_exact_dot_report.pdf), the [verification plan](docs/VERIFICATION_PLAN.md) or the [development log](DEVELOPMENT_LOG.md).

## Running it

You need ModelSim-Altera 10.1d Starter Edition. Quartus II 13.0sp1 is only needed for synthesis. From the repository root:

```
vsim -c -do sim/run_all.do          # every suite, then the summary tables (about 15 minutes)
vsim -c -do sim/directed.do         # directed suite only (under a minute)
quartus_sh -t syn/synth.tcl         # area and Fmax
```

For the waveform, open the ModelSim GUI in the repository root after `mutation.do` has been run once, and type `do sim/wave.do`.

The Starter Edition ignores concurrent assertions and does not support covergroups or `randomize()`. The benches use procedural checks, hand-written bins and `$urandom` in their place.

## Limitations

* The faults were chosen by hand to resemble common RTL mistakes. The detection rates describe this fault list and are not an estimate for bugs in general.
* Coverage means the 72 bins defined in `tb_random.sv`. Code coverage is not available in this simulator edition.
* The RTL and the reference model come from the same author. They use different arithmetic, and the hand-worked constants and an exhaustive `shortreal` comparison are there to catch a shared mistake.
* Order-experiment inputs are synthetic Gaussian values, not tensors from a trained model.
* Fmax is register to register with virtual I/O pins.

## Next steps

Replay tensors captured from an FP8-quantized network, add block scale factors for the MX formats, split the align-and-add stage to raise Fmax, and prove the handshake properties with a formal tool.

## References

[1] S. Oberman et al., *OCP 8-bit Floating Point Specification (OFP8)*, Rev. 1.1, Open Compute Project, 2026. https://www.opencompute.org/documents/ocp-8-bit-floating-point-specification-ofp8-revision-1-1-final-pdf/

The full reference list is in the report.
