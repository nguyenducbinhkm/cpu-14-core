# Contributing

## Before implementation

1. Read `docs/PROJECT_STRUCTURE_PLAN.md` and the working baseline in
   `docs/decisions/README.md`.
2. Read the relevant contract documents before implementing a module.
3. Use the baseline as written. Do not independently invent a bus, memory, or
   LL/SC protocol.
4. Propose baseline changes in a reviewed PR before the affected interface is
   frozen. Update the decision record, contract, and affected tests together.

## Branches and ownership

Use short-lived branches based on the shared integration branch. Suggested
prefixes:

- `task1/core-...` — single-core implementation and core tests.
- `task2/interconnect-...` — arbiter, bus, and memory.
- `task3/llsc-...` — reservation and atomic operations; coordinate changes to
  `bus_ctrl` with Task 2.
- `task4/system-...` — system integration, system tests, and measurement.

The team should agree whether the integration branch is named `main` or another
name before creating the shared remote. Keep that branch buildable as the
project gains build and test support.

## Recommended implementation order

1. Review and freeze the ISA, reset, memory, instruction-ROM, and data-bus
   contracts.
2. Task 1 develops the single core against the documented bus interface; Task
   2 develops arbiter/RAM/controller against the same interface. Keep module
   unit tests independent while integration is not ready.
3. Task 3 adds reservation and LL/SC behavior in coordination with Task 2;
   there must be one shared bus controller, not a second atomic controller.
4. Task 4 integrates the 14-core array and system tests after the core and
   interconnect interfaces are stable.

Avoid overlapping edits to shared interface files. Changes to
`rtl/interconnect/bus_ctrl.v` must be coordinated between Task 2 and Task 3.

## Pull requests

- Keep each PR focused on one module, contract, or test area.
- Request review from at least one other team member.
- Include the purpose, affected files/interfaces, tests run, and known
  limitations in the PR description.
- When changing an interface, update its documentation and affected tests in
  the same PR.
- Coordinate shared-file changes, especially to `bus_ctrl`, before opening or
  merging overlapping work.

## Generated files

Do not commit simulator executables, waveforms, logs, or generated reports by
default. Commit small input images or expected fixtures only when they are
intentional, reproducible, and used by regression tests.
