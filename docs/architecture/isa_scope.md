# ISA scope

**Baseline v1:** Minimal MIPS32 subset for the project. Use this contract for
implementation; change it only through a reviewed PR before the core interface
is frozen.

## Supported instructions

All encodings use the canonical MIPS32 encoding. Unsupported encodings must
raise the core's sticky `fault` output and stop that core without committing
architectural side effects. Reserved fields must have their canonical zero
values unless listed as operands in the instruction format.

| Format | Instructions | Opcode/funct | Semantics/constraints |
| --- | --- | --- | --- |
| R | `addu`, `subu`, `and`, `or`, `xor`, `nor`, `slt`, `sltu` | opcode `0`; funct `0x21`, `0x23`, `0x24`, `0x25`, `0x26`, `0x27`, `0x2A`, `0x2B` respectively | 32-bit result; `addu/subu` wrap modulo 2^32. |
| R | `sll`, `srl`, `sra` | opcode `0`; funct `0x00`, `0x02`, `0x03` | Immediate shift amount (`shamt`). `sll $zero,$zero,0` is the NOP encoding. |
| R | `jr` | opcode `0`, funct `0x08` | Jump to the value of `rs`. |
| R | `syscall` | opcode `0`, funct `0x0C`, code `0` | Completes at retirement; general syscall services and exception entry are not implemented. |
| I | `addiu`, `andi`, `ori`, `xori`, `lui`, `slti`, `sltiu` | opcode `0x09`, `0x0C`, `0x0D`, `0x0E`, `0x0F`, `0x0A`, `0x0B` respectively | `addiu` wraps; logical immediates are zero-extended, arithmetic/comparison immediates are sign-extended. |
| I | `lw`, `sw` | opcode `0x23`, `0x2B` | Aligned 32-bit word accesses only. |
| I | `beq`, `bne` | opcode `0x04`, `0x05` | Branch target is `PC+4 + (sign_extend(imm16) << 2)`. |
| I | `ll`, `sc` | opcode `0x30`, `0x38` | Aligned word operations through the shared data bus only. |
| J | `j`, `jal` | opcode `0x02`, `0x03` | Standard MIPS pseudo-direct target using the upper bits of `PC+4`; `jal` writes `PC+4` to `$31` because this design has no delay slot. |
| COP0 | `mfc0` | opcode `0x10`, `rs=0`, `sel=0`, reserved fields zero | Read-only project subset described below. |

`add`, `sub`, `addi`, byte/halfword loads and stores, variable shifts,
`jalr`, multiply/divide, `mtc0`, branch-likely instructions, interrupts, and
general exceptions are out of scope for v1. Use non-trapping arithmetic
(`addu`/`subu`/`addiu`) in programs.

## Branch and pipeline behavior

- Branch delay slots are disabled. The instruction after a taken branch or
  jump is not executed.
- Resolve control transfers in EX. Redirect the PC and flush all younger
  wrong-path instructions.
- MARS reference runs must have delayed branching disabled.

## Minimal CP0 and completion policy

- `mfc0` supports `rd=9` (`Count`) and `rd=15` (project-defined `CoreID`),
  with `sel=0`; all other CP0 reads fault. This `CoreID` mapping is a project
  extension, not a claim of full CP0 compatibility.
- `Count` resets to zero and increments once per non-reset core clock cycle,
  including stalled cycles; it continues counting after `done` until reset.
  It wraps modulo 2^32. An `mfc0` reads the current value when that
  instruction executes in EX.
- `CoreID` is the zero-extended constant input in the range 0–13.
- There is no `mtc0`, exception handler, interrupt, or general syscall
  implementation. A `syscall` instruction is the program-completion marker,
  regardless of `$v0`; assembly intended for MARS should use its exit-service
  convention (`$v0=10`) before the marker.
- `done` is asserted when `syscall` retires at WB and remains sticky; younger
  instructions do not commit. `fault` is a separate sticky indication for an
  unsupported instruction or bus error; a fault is a test failure, not
  successful completion.

## Reset

Reset is synchronous and active-high. It resets PC to `0x00400000`, clears
the 32 GPRs (with `$zero` remaining hardwired to zero), pipeline-valid state,
`Count`, `done`, `fault`, and pending core requests. Shared RAM contents are
initialized by the testbench, not cleared by core reset.
