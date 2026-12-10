# Performance metrics

**Baseline v1:** Count events at one defined point and report the run window
with every result.

- **Start:** First active rising edge after synchronous reset is deasserted.
- **End:** Rising edge on which the last expected core asserts `done`.
- **Cycles:** `done_cycle - start_cycle + 1`; both the first active rising edge
  after reset and the last core's completion edge are included, reset cycles
  are excluded.
- **Retired instructions:** Count once when a valid instruction commits at
  WB. Do not count flushed instructions, faulted instructions, or a held
  instruction more than once.
- **Per-core IPC:** `retired_i / measured_cycles`.
- **Aggregate throughput:** `sum(retired_i) / measured_cycles` over the same
  common system window, not the sum of per-core IPC values from different
  windows.
- **Memory stall cycles:** Per-core cycles blocked by an accepted data request
  while waiting for response. The acceptance-to-response interval is one
  measured cycle in v1. Report load-use stalls separately.
- **Fairness:** Per-core accepted request count, maximum number of other
  accepted requests while waiting, and maximum wait cycles from first
  continuously asserted request to acceptance.
- **LL/SC:** Count attempts, successes, failures, and retry iterations at the
  corresponding completion event.

Every result records program/image hash, simulator and version, configuration,
seed/schedule if any, cycle window, and raw counters. Do not compare runs with
different programs, windows, or metric definitions.

`scripts/run_system_tests.ps1` produces per-core counters and an aggregate row
for the deterministic 14-core LL/SC increment workload. Use `-Performance` to
select the performance-test wrapper; run separately with `-Trace` to emit the
companion event CSV. The run is valid only when all 14 cores complete without
fault and the shared counter equals 140. See
[`system_results.md`](system_results.md) for the recorded baseline and limits.
