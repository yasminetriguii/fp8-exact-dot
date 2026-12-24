# Data dictionary

All files in `results/` are written by the scripts in `sim/` and `syn/`. The inputs are generated inside the testbenches from fixed seeds, so there is no external dataset to download.

A *beat* is one accepted input transfer of four operand pairs. A *packet* is a run of beats ending with `in_last`, and it produces one result.

## mutation.csv (one row per run)

| Column | Meaning |
|---|---|
| `fault` | Fault number, 0 for the fault-free design |
| `profile` | uniform, handshake, rationed or structured |
| `seed` | Run index, 0 to 19 |
| `detected` | 1 if any check failed |
| `beats` | Beats accepted when the first check failed, or beats run if none did |
| `protocol_check` | 1 if a handshake check was among the failures |

## mutation_summary.csv

| Column | Meaning |
|---|---|
| `runs`, `detected` | Number of runs and number that caught the fault |
| `median_beats` | Median beats to detection, `>budget` if more than half the runs found nothing |
| `hazard_per_beat` | Detections divided by total beats |
| `hazard_is_upper_bound` | 1 if nothing was detected and the value is the 95% bound 3 / beats |
| `beats_for_99pct` | ln(100) / hazard, the beats needed for a 99% chance of detection |

## order.csv (one row per vector)

| Column | Meaning |
|---|---|
| `experiment` | length (vary the number of terms) or scale (vary sigma) |
| `format` | E4M3 or E5M2 |
| `sigma` | Standard deviation of both operands before quantization, dimensionless |
| `n` | Terms in the dot product |
| `trial` | Vector index, 0 to 19 |
| `distinct_exact`, `distinct_fp32`, `distinct_bf16` | Different result bit patterns seen over 16 orders |
| `fp32_wrong_of_16` | Orders in which the 24-bit accumulator missed the correctly rounded result |
| `max_relerr_fp32`, `max_relerr_bf16` | Largest relative error over the 16 orders |
| `peak_partial_sum` | Largest magnitude of the running total at any beat of any order |
| `exact_result` | Correctly rounded FP32 result |

`order_summary.csv` groups these rows by experiment, format, sigma and n.

## closure.csv

| Column | Meaning |
|---|---|
| `fault` | Fault number, 0 for the fault-free design |
| `long_tie_detects`, `overflow_detects` | 1 if that directed test caught the fault |

## coverage.csv

| Column | Meaning |
|---|---|
| `group` | operand_cross, rounding or packet_beats |
| `bin` | Bin name |
| `hits` | Times the bin was hit in the random regression |

## synthesis.csv

| Column | Meaning |
|---|---|
| `guard` | GUARD parameter. Accumulator width is 65 + GUARD bits |
| `acc_prec` | 0 for exact, otherwise significant bits kept each beat |
| `device` | Target FPGA |
| `logic_elements`, `registers`, `mult9` | Fitter resource usage. `mult9` counts embedded 9-bit multipliers |
| `fmax_mhz_slow85c` | Fmax in MHz, slow 1200 mV 85 C model |
