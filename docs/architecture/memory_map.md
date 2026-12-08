# Memory map

**Baseline v1:** Byte-addressed MIPS32 addresses; word accesses only.

## Regions and defaults

| Region | Base | Default size | Last valid byte address |
| --- | --- | --- | --- |
| Local instruction ROM (per core) | `0x00400000` | 4096 words (16 KiB) | `0x00403FFF` |
| Shared data RAM | `0x10010000` | 4096 words (16 KiB) | `0x10013FFF` |

Depths may be changed through documented module parameters without changing
the base addresses or access rules. All 14 cores have distinct instruction
images; data RAM is shared.

## Address and data rules

- Addresses are byte addresses. A word index is
  `(address - region_base) >> 2`, after checking that the full address is in
  range and `address[1:0] == 2'b00`.
- The implemented data operations are aligned 32-bit `lw`, `sw`, `ll`, and
  `sc`. No byte or halfword access is supported.
- Data is little-endian. Word-only accesses use byte enable `4'b1111`.
- The ROM image is one 32-bit hexadecimal instruction word per line, loaded
  sequentially from `0x00400000` for that core.
- Shared RAM is synchronous with the system clock: a read word is captured at
  request acceptance and returned one cycle later. Writes commit on the
  response edge.
- An instruction fetch outside the configured ROM range or a data access
  outside the RAM range / with bad alignment returns an error; it must not
  alias a valid word or partially write memory. The core raises sticky
  `fault`.
- The testbench initializes data RAM to zero or from a fixture before reset is
  released. Hardware reset does not clear the RAM array.

Keep the address constants in one shared RTL definition and use these same
limits in testbench models and expected results.
