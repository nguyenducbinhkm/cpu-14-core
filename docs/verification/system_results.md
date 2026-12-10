# Task 4 system integration baseline

## Reproduction

Run from the repository root with Icarus Verilog 12.0 and `vvp`:

```powershell
.\scripts\run_system_tests.ps1 -Trace
.\scripts\run_system_tests.ps1 -Performance
```

The functional run checks completion/fault status, bus signal validity, and
the final shared-memory counter. The performance run writes per-core and
aggregate CSV metrics. Both runs use the same deterministic workload and
record the simulator, configuration, and full SHA-256 of the ROM image.

## Recorded result

| Metric | Result |
| --- | ---: |
| Program | `system_atomic_increment` |
| ROM image SHA-256 | `61dc2bb3665661138bc904dedbb8449134c53b1ff7337f33db8cbc55fd7ab60b` |
| Configuration | 14 cores, K=10 per core, one outstanding shared-bus transaction, 4096-word instruction and data memories |
| Simulator | Icarus Verilog 12.0 (devel), `vvp` |
| System cycles | 4467 |
| Retired instructions | 4550 |
| Aggregate IPC | 1.018581 |
| Accepted requests / memory stall cycles | 2100 / 2100 |
| LL completions | 1050 |
| SC attempts / successes / failures | 1050 / 140 / 910 |
| Maximum request wait / bypass | 26 cycles / 13 accepted requests |
| Final counter (`0x10010000`) | `140` (`0x0000008C`) |

All 14 cores asserted `done`; none asserted `fault`. The trace contained 4550
retire events, 2100 request accepts, 2100 completions, 1050 LL reservations,
140 SC successes, 910 SC failures, and 14 core completion events.

Generated CSV files are intentionally ignored by Git and can be recreated:
`results/metrics/system_atomic_increment_perf.csv` and
`results/traces/system_atomic_increment.csv`.

## Scope and limitations

- The 14 ROM instances are independent and separately parameterized; the
  default SPMD run loads the same image into each one.
- The single-outstanding bus limits aggregate throughput. The recorded IPC is
  a simulator baseline for this design/configuration, not a hardware timing
  result.
- This workload validates shared-word LL/SC contention, progress, completion,
  trace, and metric collection. It does not cover every supported instruction
  or workload.
- A MARS comparison was not run for this system workload. The RTL result above
  is not presented as an independent ISA-reference result.
