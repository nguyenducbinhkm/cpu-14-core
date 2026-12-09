# Multicore LL/SC programs

Assembly workloads for Task 3 (synchronization). Expected results:
`programs/expected/multicore/README.md`.

| Program | What it exercises |
| --- | --- |
| `atomic_add.asm` | ll/sc increment of one shared counter (heavy contention on one word) |
| `atomic_swap.asm` | ll/sc exchange of unique tokens; checks no swap is lost or duplicated |
| `atomic_or.asm` | ll/sc OR of a per-core bit; a lost update would drop a bit |
| `atomic_and.asm` | ll/sc AND clearing a per-core bit; a lost update would restore a bit |
| `spinlock.asm` | ll/sc test-and-set lock around a non-atomic critical section, with an overlap detector |

## Conventions

- **SPMD:** every core runs the same image and reads its ID with
  `mfc0 rt, $15` (project CoreID). MARS returns 0, so a MARS run is core 0.
- **ISA:** only the subset in `docs/architecture/isa_scope.md`. Variable shifts
  (`sllv`) are not available; per-core bit masks are built with a short
  `sll` loop. Pseudo-instructions used (`li`, `la`) expand only to
  `addiu`/`lui`/`ori`.
- **Data:** shared variables are declared in `.data`, so they start at
  `0x10010000` with fixed offsets documented in each source header.
- **Iterations:** `.eqv K 100` at the top of each file.
- **Completion:** `li $v0, 10` then `syscall` (MARS exit; RTL `done`). A lock
  is always released before `syscall`.
