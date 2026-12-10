# MIPS 14-core CPU project

Repository for a 14-core MIPS32 subset CPU simulation and evaluation project.
The project structure and intended scope are described in
[`docs/PROJECT_STRUCTURE_PLAN.md`](docs/PROJECT_STRUCTURE_PLAN.md).

## Current status

Task 1's single-core RTL and Task 2/3 interconnect, shared memory, and LL/SC
regressions are implemented against the working v1 contracts. Task 4 now
includes the 14-core system top, a shared-memory LL/SC integration workload,
system checks, optional event tracing, and metric output. The workload passes
its final-state test; MARS comparison and broader system workload coverage
remain open (see [`docs/verification/system_results.md`](docs/verification/system_results.md)).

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
- `scripts/`, `filelists/`: simulator runners and source lists.
- `results/`, `waves/`: generated outputs; large/generated files are not tracked.

## Build and tests

Run the relevant regression from the repository root on Windows PowerShell:

```powershell
.\scripts\run_core_tests.ps1
.\scripts\run_interconnect_tests.ps1
.\scripts\run_llsc_tests.ps1
.\scripts\run_system_tests.ps1 -Trace
.\scripts\run_system_tests.ps1 -Performance
```

The system runner writes generated metrics and optional trace CSV files under
`results/`; `-DumpWave` creates an ignored VCD under `waves/`. The working HDL
baseline is Verilog-2001 with Icarus Verilog/`vvp`; exact versions and verified
commands are recorded in [`docs/verification/tool_setup.md`](docs/verification/tool_setup.md).

## Contributing

Read [`CONTRIBUTING.md`](CONTRIBUTING.md) and review the architecture/interface
contracts before starting work on a dependent module.
