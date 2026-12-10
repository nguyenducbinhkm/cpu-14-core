# Verification test plan

**Baseline v1:** Layered verification. Every test has a finite timeout and a
non-zero process exit on failure.

## Unit tests

- **Core:** Every supported instruction/control decode, ALU edge cases,
  `$zero`, forwarding priority, load-use bubble, taken/not-taken branch,
  wrong-path flush, memory stall, reset, and unsupported-instruction fault.
- **Arbiter:** Each requester alone; all 14 together; persistent requests;
  pointer wrap 13→0; invalid pointer 14/15; reset; no-request; and fairness.
- **Bus/RAM:** Read/write, address boundaries, alignment/out-of-range error,
  response owner, request stability, no duplicate write, and reset abort.
- **Reservation table/LL-SC:** LL set/replacement, SC success and failure,
  repeated SC, invalidation by same-core and other-core stores, reset, and
  contending cores.
- **Task 2 + Task 3 bus integration:** `tb_bus_ctrl` instantiates the production
  bus controller and shared RAM; the bus controller contains the production
  LL/SC controller and reservation table. Verify LL/SC success/failure,
  external-store invalidation, simultaneous SC contention, response routing,
  and reset abort through the real request/response path.

## Integration tests

- **Single core:** Run instruction sequences covering the full supported ISA,
  forwarding and stalls, jumps/branches with no delay slot, memory, LL/SC,
  `mfc0`, and `syscall`. Compare architectural state or defined invariants
  against MARS/reference behavior where applicable.
- **Interconnect:** Run all 14 requesters with continuous and intermittent
  traffic. Verify each response reaches only its owner and no accepted
  transaction is lost or duplicated.
- **LL/SC contention:** Force two or more cores to reserve and conditionally
  update the same word. Check outcomes against the serialized accepted order.
  `tb_ll_sc` also stress-tests 2- and 14-requester LL/SC retry agents against a
  cycle-accurate reference bus; this supplements, but does not replace, the
  production bus-level test above.

## System acceptance

- Instantiate all 14 cores, each with an independently parameterized local
  instruction ROM (the SPMD workload may load the same image into each ROM),
  and one shared RAM.
- Require every expected core to assert `done`; any `fault`, X/Z on a
  correctness-critical control, or timeout fails the test.
- Check final shared-memory invariants rather than assuming a particular
  instruction interleaving.
- Run the Task 4 LL/SC increment workload through `system_top`; require exactly
  ten successful increments per core and final counter value 140.
- Record per-core retire, request, stall, wait/fairness, and LL/SC counters;
  optionally emit the versioned system event trace.
- Run the same deterministic input/configuration twice and compare final
  architectural results.
- Optional traces/waveforms must not change the functional result.

## Fairness and progress criteria

When a core keeps `req_valid` asserted and every accepted transaction
completes, at most 13 other accepted requests may pass it before acceptance.
The testbench uses a finite watchdog chosen for its workload; it must report
the stalled core and transaction state on timeout. Do not claim a universal
cycle limit when transaction latency or testbench backpressure differs.

## Regression policy

Unit tests run with the module change. Interface changes require affected core,
interconnect, and system integration tests. A test failure exits non-zero;
`$finish` is not a pass/fail mechanism.
