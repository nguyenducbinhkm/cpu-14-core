# Architecture decisions

## Working baseline v1

The choices below are the project's implementation baseline, derived from
`docs/PROJECT_STRUCTURE_PLAN.md`. Implement against them unless the team changes
one through a reviewed PR **before** the affected interface or module is
frozen. A change to an interface requires updates to this table, the owning
contract, and affected tests.

| Topic | Working decision | Status |
| --- | --- | --- |
| ISA | MIPS32 subset in `architecture/isa_scope.md`; no RV32I, delay slots, general exceptions, or unsupported-instruction side effects. | Baseline v1 |
| CP0/syscall | Read-only `mfc0` for Count (rd 9) and project CoreID (rd 15); `syscall` ends a core; no `mtc0`/exception handler. | Baseline v1 |
| Pipeline | Five in-order stages, EX control resolution, youngest-first forwarding, load-use bubble, flush younger work on redirect. | Baseline v1 |
| Instruction ROM | Per-core, combinational read; 4096 words default from `0x00400000`; one 32-bit hex word per line. | Baseline v1 |
| Memory map | Shared word RAM at `0x10010000`, 4096 words default; aligned 32-bit accesses only; little-endian. | Baseline v1 |
| Data bus | `req_valid/req_ready`, followed by one-cycle `rsp_valid`; one outstanding transaction globally; owner held through response. | Baseline v1 |
| Arbitration | 14-requester round-robin; advance pointer on acceptance; pointer invalid values normalize to 0. | Baseline v1 |
| LL/SC | One aligned-word reservation per core; global serialization; every committed same-word write invalidates matching reservations. | Baseline v1 |
| Reset | Shared synchronous active-high reset; abort pending operation, no partial write, clear pipeline/controller/reservations; testbench initializes RAM. | Baseline v1 |
| HDL/tooling | Verilog-2001, Icarus Verilog/`vvp` baseline; GTKWave optional; record exact installed versions before publishing benchmark results. | Baseline v1 |
| Reference | MARS with delayed branching disabled; record exact version and configuration before creating golden results. | Baseline v1 |

## Change record

For any decision that changes this baseline, add a row or a dated entry with
the decision, rationale, affected interfaces/tests, and reviewer(s). Do not
silently let independent branches establish conflicting contracts.

| Date | Decision | Rationale | Affected | Status / reviewer |
| --- | --- | --- | --- | --- |
| 2026-12-09 | Add LL/SC module boundary: combinational `ll_sc_controller` + `reservation_table14` storage, both owned by `bus_ctrl` in the response cycle (`docs/architecture/ll_sc_protocol.md`, "Module integration"). | Baseline v1 defined LL/SC behavior but not the module boundary; Task 2 and Task 3 need a shared contract. Keeps one transaction controller and makes SC decision, RAM write, and reservation updates atomic at one response edge. | `bus_ctrl.v`, `rtl/sync/*`, `tb_bus_ctrl`, `tb_ll_sc` | Implemented; Task 2/3 regressions pass |
