# Pipeline and hazards

**Implementation baseline v1:** Five in-order stages: IF, ID, EX, MEM, WB.

For the RTL-derived datapath diagram and mapping to source files, see
[`mips32_5stage_core.md`](mips32_5stage_core.md).

## Stage and control-transfer rules

- IF reads the local ROM combinationally at the byte-address PC.
- ID decodes instructions and reads the register file.
- EX performs ALU operations, comparisons, effective-address generation, and
  control-transfer resolution.
- MEM issues and completes the single data-bus transaction for `lw`, `sw`,
  `ll`, or `sc`.
- WB commits register results. An instruction may retire/commit only once.
- A `syscall` is a terminal instruction: assert sticky `done` when it retires
  at WB and prevent all younger instructions from committing.
- Control transfers resolve in EX. A taken branch/jump redirects to the target
  and flushes every younger instruction; there is no delay slot.

## Data hazards

- Forward the newest available value first from EX/MEM, then MEM/WB. Never
  forward a load result from EX/MEM before the response is available.
- Insert one bubble for an unresolved load-use dependency; continue to stall
  if a data-bus response is still pending.
- Forward store data and branch/jump source operands using the same youngest
  producer priority.
- `$zero` always reads as zero and ignores writes.

## Memory backpressure and completion

When a memory instruction reaches MEM, hold the request stable through
`req_valid && req_ready`. After acceptance, deassert the request and retain the
instruction/result state until its response arrives. Stall younger instructions
while the operation is pending. Older WB work must not be replayed, and the
memory instruction must not issue or retire more than once.

On response, complete the memory instruction exactly once, then release the
pipeline. On reset, clear all pipeline-valid and pending-request state.

## Reset and unsupported operations

Synchronous active-high reset initializes PC to `0x00400000`, clears pipeline
valid bits and architectural registers, and resets per-core completion/fault
state. Unsupported instructions or bus errors raise sticky `fault` and stop
that core without an architectural side effect.
