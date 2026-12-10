# MIPS 14-core CPU project

Repository for a 14-core MIPS32 subset CPU simulation and evaluation project.
The project structure and intended scope are described in
[`docs/PROJECT_STRUCTURE_PLAN.md`](docs/PROJECT_STRUCTURE_PLAN.md).

## Current status

Task 1's single-core RTL, unit tests, integration regression, filelists, and
runner are implemented against the working v1 contracts. Interconnect/shared
memory, LL/SC reservation control, 14-core integration, and full-system tests
remain for the other tasks.

## Project scope

- One shared MIPS32 subset implementation instantiated as 14 cores.
- A local instruction ROM for each core and shared data memory.
- A 14-requester round-robin interconnect.
- LL/SC support with shared reservation/invalidation handling.
- Unit, integration, and system-level verification.

The implementation baseline is recorded in
[`docs/decisions/README.md`](docs/decisions/README.md). Read the linked ISA,
memory, bus, and LL/SC contracts before taking an implementation task. Any
proposed change must be reviewed and reflected in the affected tests.

## Repository layout

- `docs/`: architecture, interfaces, verification, and decisions.
- `rtl/`: synthesizable RTL modules.
- `tb/`: unit, integration, and system testbenches.
- `programs/`: assembly sources, instruction images, and expected results.
- `scripts/`, `filelists/`: simulation support, to be added during bootstrap.
- `results/`, `waves/`: generated outputs; large/generated files are not tracked.

## Build and tests

Task 1's core checks can be run from the repository root with
`.\scripts\run_core_tests.ps1` on Windows PowerShell. Other task and full-system
test runners will be added with their modules. The working HDL baseline is
Verilog-2001 with Icarus Verilog/`vvp`; exact versions and verified commands
must be recorded in [`docs/verification/tool_setup.md`](docs/verification/tool_setup.md)
before publishing regression or benchmark results.

## Contributing

Read [`CONTRIBUTING.md`](CONTRIBUTING.md) and review the architecture/interface
contracts before starting work on a dependent module.
