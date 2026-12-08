# MARS reference procedure

**Baseline v1:** Use MARS as a single-core functional reference for the
supported MIPS32 subset. Record the exact executable version before creating
committed golden results.

- Disable delayed branching.
- Assemble at the planned text base `0x00400000`; use the shared data base
  `0x10010000` for test data.
- Export one 32-bit instruction word per line for each core's ROM image.
- For a program intended to terminate in MARS, use its exit syscall convention
  (`$v0=10` before `syscall`). In RTL the `syscall` instruction is only a
  completion marker; general MARS syscall services are not implemented.
- Compare registers/memory or program invariants after completion. For
  multicore tests, compare linearizable invariants/final state, not an assumed
  instruction-by-instruction interleaving.

Record the MARS version, delayed-branch setting, image-generation steps, and
intentional simulator differences with every reference fixture. Do not use
MARS output as a reference for unsupported instructions or CP0 project
extensions.
