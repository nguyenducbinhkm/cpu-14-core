# Core and instruction ROM interface

**Baseline v1:** One core module is instantiated 14 times; instruction reads
are combinational.

## Core ports

| Port | Direction | Width | Contract |
| --- | --- | ---: | --- |
| `clk` | input | 1 | Shared system clock. |
| `reset` | input | 1 | Synchronous, active-high; common to all cores and system state. |
| `core_id` | input | 4 | Constant ID 0–13 for an instance; stable while out of reset. |
| `imem_addr` | output | 32 | Byte address; reset PC is `0x00400000`. |
| `imem_data` | input | 32 | Combinational instruction word from this core's ROM. |
| `imem_error` | input | 1 | Asserted when `imem_addr` is misaligned or outside the configured ROM range. |
| `retire_valid` | output | 1 | High for the cycle before the rising edge at which one instruction commits. |
| `retire_pc` | output | 32 | PC of the instruction retiring; valid only with `retire_valid`. |
| `retire_instr` | output | 32 | Encoding of the instruction retiring; valid only with `retire_valid`. |
| `done` | output | 1 | Sticky when `syscall` retires at WB. |
| `fault` | output | 1 | Sticky on unsupported instruction or bus error; distinct from `done`. |

## Instruction ROM

- `imem_data` is available combinationally from `imem_addr`; no fetch handshake
  or ROM wait state is required.
- Each ROM is independently initialized from one 32-bit hexadecimal word per
  line, with the first word at `0x00400000`.
- Default capacity is 4096 words per core and may be changed with a parameter.
- The ROM asserts `imem_error` for a misaligned or out-of-range address; the
  core raises sticky `fault` and stops. It must not silently execute a valid
  instruction.

The system integration owns the common reset and Core ID assignment. These
signal names and timing are the implementation baseline; changes require a
reviewed interface PR and updates to the core and system tests.
