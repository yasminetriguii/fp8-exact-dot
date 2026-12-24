# Verification plan

## Requirements and evidence

| ID | Requirement | Checked by | Result |
|---|---|---|---|
| R1 | The result equals the exact sum of products rounded once to FP32, ties to even | D03 to D13, D19 to D21, D27, random regression | Pass |
| R2 | The result does not depend on the order of the terms | `tb_order`, 440 vectors in 16 orders | Pass, 0 vectors disagree |
| R3 | 10,699 worst-case beats fit, and the next one raises `out_overflow` | D22, D23, D24 | Pass |
| R4 | NaN and infinity follow IEEE 754 rules, using the OFP8 encodings | D14 to D18, random regression | Pass |
| R5 | A stalled result does not change and no beat is lost or repeated | D26, stability monitor in `tb_core.svh`, 26,979 stalled cycles in the random regression | Pass |
| R6 | Reset clears all packet state, including in the middle of a packet | D01, D25, random resets | Pass |
| R7 | Latency is 5 cycles and one beat is accepted per cycle when not stalled | D02 | Pass |
| R8 | Every injected fault is caught by at least one suite | `tb_mutation`, `tb_closure` | Pass, 25 of 25 |

The range limit in R3 comes from the largest product, 57344^2 = 49 * 2^58 grid units. The signed 80-bit accumulator holds magnitudes below 2^79, so floor(2^79 / (4 * 49 * 2^58)) = 10,699 beats of four worst-case products fit.

## How results are checked

The reference model in `tb/fp8_ref_pkg.sv` avoids the methods used in the RTL. Operands become real numbers through the OFP8 formulas, products are exact in double precision, sums are held in two 64-bit integers, and rounding compares a remainder with one half. The directed suite adds two independent checks, constants worked out by hand and a `shortreal` comparison for all finite single products.

Protocol checks are procedural because the Starter Edition ignores concurrent assertions. They cover stability while stalled, unknown values on a valid output, results with no matching packet, and results that never arrive.

## Stimulus profiles

| Profile | Description |
|---|---|
| uniform | Uniform bytes, 1 to 16 beats per packet, no gaps or stalls |
| handshake | uniform, with a 25% chance of an input gap, 25% output back-pressure, and a reset in the middle of 1 packet in 50 |
| rationed | handshake, with NaN and infinity codes limited to about 0.1% of operands |
| structured | rationed, mixed with maximum-magnitude runs up to 64 beats, exact cancellation, rounding ties, subnormals, and placed special values |

## Functional coverage (user-defined bins)

| Group | Bins | Hit |
|---|---|---|
| Operand class of A x operand class of B x format | 61 | 61 |
| Rounding outcome (exact, down, up, tie down, tie up, carry out) | 6 | 6 |
| Packet length (1, 2 to 4, 5 to 16, 17 to 42, 43 to 64) | 5 | 5 |

Every one of these bins was hit while fault 18 went undetected. The packet-length bins stop at 64 beats and the fault needs at least 84, so full coverage of the bins that were written did not reveal the bin that was missing.

## Injected faults

Median beats to first detection over 20 seeds. A count in brackets means fewer than 20 runs detected the fault. A dash means no run did.

| # | Fault | uniform | handshake | rationed | structured | directed closure |
|---|---|---|---|---|---|---|
| 1 | subnormal exponent off by one | 22.5 | 35.5 | 33 | 18 | long tie |
| 2 | hidden bit set on subnormals | 40.5 | 30 | 22.5 | 11.5 | - |
| 3 | negative E4M3 NaN missed | 65.5 | 69 | >20,000 (3/20) | 772 | - |
| 4 | E4M3 top exponent read as NaN | 30 | 27 | 17 | 14 | - |
| 5 | E5M2 infinity missed | 115 | 120 | >20,000 (9/20) | 631 | - |
| 6 | inf x 0 not NaN | 13,448 (12/20) | >20,000 (6/20) | - | 1,948.5 | - |
| 7 | inf - inf not NaN | 2,108 | 1,093.5 | - | 3,079.5 (19/20) | - |
| 8 | NaN not sticky | 22 | 29.5 | 8,822.5 (17/20) | 319.5 | - |
| 9 | NaN leaks into next packet | 33 | 41.5 | 3,793.5 | 175.5 | - |
| 10 | sign uses OR | 14.5 | 18 | 14.5 | 15.5 | - |
| 11 | shift count loses top bit | 19.5 | 18.5 | 10 | 12 | both |
| 12 | lane sum one bit short | - | - | - | 125 | overflow |
| 13 | lane 2 negate misses +1 | 70.5 | 143 | 73 | 30 | - |
| 14 | accumulator cut to 72 bits | - | - | - | 216.5 | long tie |
| 15 | no clear after back-to-back | 29.5 | 44 | 21 | 21 | - |
| 16 | ties round away | 585.5 | 660.5 | 654 | 131.5 | - |
| 17 | truncates | 28 | 31 | 14.5 | 28 | long tie |
| 18 | sticky drops 8 low bits | - | - | - | - | long tie |
| 19 | rounding carry lost | >20,000 (2/20) | >20,000 (2/20) | >20,000 (5/20) | >20,000 (8/20) | - |
| 20 | final negate misses +1 | 86.5 | 116.5 | 124 | 35.5 | - |
| 21 | accumulates while stalled | - | 133 | 61.5 | 57 | - |
| 22 | output overwritten in stall | - | 692.5 | 507 | 106 | - |
| 23 | reset leaves state | - | 1,083.5 | 440 | 528 | - |
| 24 | format not pipelined | 46.5 | 22.5 | 10.5 | 14 | - |
| 25 | overflow flag stuck at 0 | - | - | - | - | overflow |

The fault-free design ran through the same campaign (80 runs of 20,000 beats) with no false alarm.

Detection rates in `results/mutation_summary.csv` treat each beat as an independent chance of detection. With D detections in T total beats the estimate is D / T. With no detections the table gives the 95% upper bound 3 / T, about 7.5e-6 per beat for 20 runs of 20,000 beats.
