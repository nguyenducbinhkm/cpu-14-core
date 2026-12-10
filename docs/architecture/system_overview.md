# System overview

**Implementation baseline v1.**

For the detailed datapath of one RTL core instance, see
[`mips32_5stage_core.md`](mips32_5stage_core.md).

```mermaid
flowchart LR
    subgraph C[14 MIPS32 cores]
        C0[Core 0] --- R0[Local instruction ROM 0]
        CN[Core 1..13] --- RN[Local instruction ROM 1..13]
    end
    C -->|14 requesters| A[Round-robin arbiter]
    A --> B[Single-outstanding bus controller]
    B <--> M[Shared data RAM]
    B <--> L[LL/SC reservation table]
    B -->|response to captured owner| C
```

The implementation has one core module instantiated 14 times. Each instance
fetches from its own combinational instruction ROM. Data requests pass through
one round-robin arbiter and one controller to shared word-addressed RAM.
Reservation checks, RAM writes, and invalidation are serialized in that
controller transaction path.

All cores and system state use one clock and one synchronous active-high reset.
Core IDs are fixed to 0–13. Each core exposes sticky `done` and `fault`
indicators. `syscall` marks normal completion; unsupported instructions and
bus errors fault the core.

The deliberately conservative single-outstanding bus is the v1 correctness
baseline. Optimize throughput only after the functional and atomicity tests
pass; any change to transaction concurrency must update the bus and LL/SC
contracts and their tests together.

The synthesizable integration is `rtl/system/system_top.v`. Each core has a
separately parameterized local ROM image; the default system workload uses one
SPMD image in all 14 ROM instances. `tb/system/tb_system_top.v` verifies that
all cores complete and that the shared LL/SC counter reaches 140. Run
`scripts/run_system_tests.ps1`; optional trace and performance outputs are
described in the verification documents.
