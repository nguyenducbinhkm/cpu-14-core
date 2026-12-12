# Tool setup

**Working baseline:** Verilog-2001, Icarus Verilog (`iverilog`) and `vvp` for
compile/simulation; GTKWave is optional for VCD inspection. MARS is the
single-core ISA reference with delayed branching disabled.

Before the first reproducible regression or benchmark, record exact tool
versions and verified commands here. Do not commit simulator/tool binaries.

## Required command behavior

- Compile from repository root using a checked-in filelist/script.
- Return a non-zero exit code on compile failure, assertion failure, or
  timeout.
- Keep generated executables, logs, and waveforms in ignored output paths.
- `make test` and platform-specific runner equivalents should use the same
  source filelists and pass/fail rules.

## Task 1 core regression

From the repository root on Windows PowerShell, run:

```powershell
.\scripts\run_core_tests.ps1
```

The script runs the ALU unit test and the single-core integration regression.
It writes temporary simulator executables under the ignored `build/` folder.

## 14-core system regression

From the repository root, run the complete Task 4 workload and metric test:

```powershell
.\scripts\run_system_tests.ps1 -Trace
.\scripts\run_system_tests.ps1 -Performance
```

`-Trace` writes a CSV event trace under `results/traces/`; `-Performance`
selects the performance-test wrapper and names its metrics output separately.
`-DumpWave` writes `waves/system_top.vcd`, which can be opened in GTKWave.
Generated output directories are created by the script; simulator binaries
remain under the ignored `build/` directory. The workload and expected final
counter are documented in `programs/expected/multicore/README.md`.

## Task 2 and Task 3 regressions

```powershell
.\scripts\run_interconnect_tests.ps1
.\scripts\run_llsc_tests.ps1
```

`run_llsc_tests.ps1` runs the LL/SC unit tests (`tb_ll_sc_controller`,
`tb_reservation_table14`), the integrated bus test (`tb_bus_ctrl`), the
14-requester stress test (`tb_ll_sc`), and the five multicore programs on the
real 14-core `system_top` (`tb_llsc_programs_<program>`; expected invariants in
`programs/expected/multicore/README.md`).

## Paths with non-ASCII characters

The Windows builds of `iverilog`, `vvp`, and Java (MARS) cannot open absolute
paths that contain non-ASCII characters, such as a repository cloned under a
Vietnamese folder name. Every script therefore runs from the repository root
and passes only repository-relative paths (`build/...`, `results/...`,
`filelists/...`) to these tools. Keep new scripts and commands relative.

## Version record

| Tool | Baseline | Verified version/command |
| --- | --- | --- |
| HDL | Verilog-2001 | `iverilog -g2001 -Wall` |
| Simulator | Icarus Verilog + `vvp` | `Icarus Verilog version 12.0 (devel)`, `vvp 12.0 (devel)` |
| Waveform viewer | GTKWave (optional) | Bundled with the Windows Icarus installer on some hosts (`C:\iverilog\gtkwave\bin\gtkwave.exe`); VCD dump via `-DumpWave` or a testbench's `+WAVE` |
| ISA reference | MARS, delayed branching off | Record exact version and launch/configuration. |
| Python | Only if scripts require it | Record version when a Python script is introduced. |
