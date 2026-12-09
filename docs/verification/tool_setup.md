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

## Version record

| Tool | Baseline | Verified version/command |
| --- | --- | --- |
| HDL | Verilog-2001 | `iverilog -g2001 -Wall` |
| Simulator | Icarus Verilog + `vvp` | `Icarus Verilog version 14.0 (devel)`, `vvp 14.0 (devel)` |
| Waveform viewer | GTKWave (optional) | Not installed on current host; VCD dump supported via `-DumpWave` |
| ISA reference | MARS, delayed branching off | Record exact version and launch/configuration. |
| Python | Only if scripts require it | Record version when a Python script is introduced. |
