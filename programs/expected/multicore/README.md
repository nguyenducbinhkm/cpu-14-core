# Expected results — multicore LL/SC programs

Sources: `programs/asm/multicore/*.asm`. Multicore results are checked as
**final-state invariants**, not as an instruction-by-instruction interleaving
(`docs/verification/mars_reference.md`). `N` is the number of cores that run
the program to `done`; `K = 100` (`.eqv K` in each source).

All checks assume shared RAM is initialized from the program's `.data`
section before reset is released, every participating core asserts `done`,
no core asserts `fault`, and there is no timeout.

## Invariants

### Task 4 system-level smoke workload

`system_atomic_increment.asm` uses a fixed 11-word image and performs ten
successful LL/SC increments per core on the shared word at `0x10010000`.
With all 14 cores enabled and the data RAM initialized to zero, the system
testbench requires every core to complete without fault and the final counter
to equal `140` (`0x0000008C`). The runner hashes the exact `.hex` image and
records it with the simulator/configuration in the generated metrics and trace.
This RTL system test is not a MARS comparison.

| Program | Word (address) | Expected after all N cores are done |
| --- | --- | --- |
| `atomic_add` | `counter` (`0x10010000`) | `N*K` |
| `atomic_add` | `sc_fail[i]` (`0x10010004 + 4*i`) | informative only (failed `sc` count of core `i`) |
| `atomic_swap` | `x` (`0x10010000`) | `(x & 0xFFFF) == K` |
| `atomic_swap` | `x`, `old_sum[i]` (`0x10010004 + 4*i`) | `x + sum_i old_sum[i] == S(N)` (mod 2^32) |
| `atomic_swap` | `x`, `old_xor[i]` (`0x1001003C + 4*i`) | `x ^ xor_i old_xor[i] == X(N)` |
| `atomic_or` | `flags` (`0x10010000`) | `(1 << N) - 1` |
| `atomic_and` | `flags` (`0x10010000`) | `0xFFFFFFFF & ~((1 << N) - 1)` |
| `spinlock` | `lock` (`0x10010000`) | `0` |
| `spinlock` | `counter` (`0x10010004`) | `N*K` |
| `spinlock` | `owner` (`0x10010008`) | `0` |
| `spinlock` | `errors` (`0x1001000C`) | `0` |

For `atomic_swap`, core `i` swaps in tokens `T(i,r) = ((i+1) << 16) | r`,
`r = 1..K`; `S(N)` is the sum and `X(N)` the XOR of all `N*K` tokens:

```
S(N) = (K * N*(N+1)/2) << 16  +  N * K*(K+1)/2      (mod 2^32)
X(N) = XOR over i < N, r = 1..K of T(i,r)
```

## Reference values

| N | `atomic_add` counter | `atomic_or` flags | `atomic_and` flags | `atomic_swap` S(N) | `atomic_swap` X(N) | `spinlock` counter |
| ---: | --- | --- | --- | --- | --- | --- |
| 1 | `0x00000064` | `0x00000001` | `0xFFFFFFFE` | `0x006413BA` | `0x00000064` | `0x00000064` |
| 2 | `0x000000C8` | `0x00000003` | `0xFFFFFFFC` | `0x012C2774` | `0x00000000` | `0x000000C8` |
| 14 | `0x00000578` | `0x00003FFF` | `0xFFFFC000` | `0x2905142C` | `0x00000000` | `0x00000578` |

## MARS reference run (N = 1)

MARS returns 0 for `mfc0 $15`, so a MARS run is core 0 alone. Each program
was assembled and run with MARS 4.5 (`tool/Mars.jar`, delayed branching off,
default memory configuration) from the repository root, for example:

```
java -jar ../tool/Mars.jar nc 100000 0x10010000-0x10010040 programs/asm/multicore/atomic_swap.asm
```

Observed final memory, all matching the N = 1 row above:

| Program | Observed |
| --- | --- |
| `atomic_add` | `counter = 0x00000064`, `sc_fail[0] = 0` |
| `atomic_swap` | `x = 0x00010064`, `old_sum[0] = 0x00631356`, `old_xor[0] = 0x00010000` → sum `0x006413BA`, xor `0x00000064` |
| `atomic_or` | `flags = 0x00000001` |
| `atomic_and` | `flags = 0xFFFFFFFE` |
| `spinlock` | `lock = 0`, `counter = 0x00000064`, `owner = 0`, `errors = 0` |

Every assembled instruction word was checked against the subset in
`docs/architecture/isa_scope.md` (no pseudo-instruction expands outside it).
The MARS path above is relative because Java on Windows fails to open paths
containing Vietnamese characters.

## RTL regression on 14 cores

`tb/system/tb_llsc_programs.v` runs each program on the real `system_top`
with all 14 cores executing the same image and checks the N = 14 row above,
plus exactly `N*K = 1400` successful SC responses. `scripts/run_llsc_tests.ps1`
runs all five (`tb_llsc_programs_<program>`). Reference run (Icarus Verilog
12.0):

| Program | Cycles to last `done` | SC ok | SC fail (retried) |
| --- | ---: | ---: | ---: |
| `atomic_add` | 45,454 | 1,400 | 9,100 |
| `atomic_swap` | 48,038 | 1,400 | 10,585 |
| `atomic_or` | 32,324 | 1,400 | 6,175 |
| `atomic_and` | 32,325 | 1,400 | 6,175 |
| `spinlock` | 315,035 | 1,400 | 18,109 |

### Images

The test loads `programs/hex/core00/<program>.hex` into every core's ROM and
`programs/hex/data/<program>.hex` into shared RAM. Regenerate them from the
repository root with MARS 4.5 (delayed branching off, default memory map):

```
java -jar ../tool/Mars.jar nc a dump .text HexText programs/hex/core00/<program>.hex dump .data HexText build/<program>_data.hex programs/asm/multicore/<program>.asm
```

MARS pads `.data` to 1024 words with zeros; the committed data image keeps
only the words each program declares (`atomic_add` 15, `atomic_swap` 29,
`atomic_or` 1, `atomic_and` 1, `spinlock` 4). The remaining RAM words start
at zero.
