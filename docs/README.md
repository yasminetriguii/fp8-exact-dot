# Screenshots

Unedited captures of the ModelSim-Altera 10.1d session, in the order the work happened (24 December 2026).

| File | What it shows |
|---|---|
| `01_portal_modelsim_launch.jpg` | ModelSim-Altera 10.1d starting from the uOLabs+ portal |
| `02_modelsim_version.jpg` | Version notice, ModelSim ALTERA STARTER EDITION 10.1d |
| `03_language_feature_probe.jpg` | The licence probe. `$urandom` and 128-bit integers work; concurrent assertions report "supported only in Questasim" |
| `04_directed_first_pass.jpg` | First run of the directed suite, 26 tests at that point |
| `05_reserved_word_error.jpg` | Compile failure in `tb_random.sv`: `bins` is a reserved word |
| `06_random_regression.jpg` | The same bench after the fix, one million beats and no mismatches. The fault campaign and the order experiment are still running in the background |
| `07_order_experiment_finished.jpg` | Order experiment complete: 152 of 440 vectors met the 24-bit bound and none of them disagreed |
| `08_fault_18_survives.jpg` | Fault 18 undetected in all 80 random runs |
| `09_closure_tests.jpg` | The two directed tests written in response, run against all 25 faults |
| `10_waveform_full.jpg` | Wave window for the stall scenario, correct RTL first and fault 21 second |
| `11_waveform_stall_correct.jpg` | Close-up of the stall with correct RTL: the accumulator holds for five cycles |
| `12_waveform_stall_faulty.jpg` | The same five cycles with fault 21: the accumulator keeps adding |
| `13_counter_fix_and_synthesis.jpg` | Finite-packet counts after the counter fix, and the Quartus II results |
| `14_full_rerun_identical.jpg` | Full rerun from `run_all.do`, with all four data files identical to the first run |
