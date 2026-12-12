param(
    [switch]$DumpWave
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $RepoRoot

try {
    $BuildDir = Join-Path $RepoRoot "build"
    $WavesDir = Join-Path $RepoRoot "waves"
    if (-not (Test-Path $BuildDir)) { New-Item -ItemType Directory -Path $BuildDir | Out-Null }
    if (-not (Test-Path $WavesDir)) { New-Item -ItemType Directory -Path $WavesDir | Out-Null }

    $Tests = @(
        @{
            Name = "tb_ll_sc_controller"
            Sources = @(
                "rtl/sync/ll_sc_controller.v",
                "tb/unit/tb_ll_sc_controller.v"
            )
        },
        @{
            Name = "tb_reservation_table14"
            Sources = @(
                "rtl/sync/reservation_table14.v",
                "tb/unit/tb_reservation_table14.v"
            )
        },
        @{
            Name = "tb_bus_ctrl"
            Sources = @(
                "rtl/memory/local_instruction_rom.v",
                "rtl/memory/shared_data_ram.v",
                "rtl/sync/reservation_table14.v",
                "rtl/sync/ll_sc_controller.v",
                "rtl/interconnect/arbiter_rr14.v",
                "rtl/interconnect/request_mux14.v",
                "rtl/interconnect/response_demux14.v",
                "rtl/interconnect/bus_ctrl.v",
                "tb/unit/tb_bus_ctrl.v"
            )
        },
        @{
            Name = "tb_ll_sc"
            Sources = @(
                "rtl/sync/reservation_table14.v",
                "rtl/sync/ll_sc_controller.v",
                "tb/integration/tb_ll_sc.v"
            )
        }
    )

    # System-level LL/SC programs on the real 14-core system_top
    # (programs/asm/multicore, expected invariants in programs/expected/multicore).
    $Programs = @("atomic_add", "atomic_swap", "atomic_or", "atomic_and", "spinlock")
    for ($id = 0; $id -lt $Programs.Count; $id++) {
        $Tests += @{
            Name = "tb_llsc_programs_" + $Programs[$id]
            Sources = @(
                "-s", "tb_llsc_programs",
                "-P", "tb_llsc_programs.PROG_ID=$id",
                "-f", "filelists/rtl_system.f",
                "tb/system/tb_llsc_programs.v"
            )
        }
    }

    $Passed = 0
    $Failed = 0

    foreach ($t in $Tests) {
        $TestName = $t.Name
        # Relative to the repository root: iverilog/vvp on Windows cannot open
        # absolute paths that contain non-ASCII characters (e.g. Vietnamese folders).
        $OutVvp = "build/$TestName.vvp"

        Write-Host ""
        Write-Host "=== Running $TestName ==="

        $CompileArgs = @("-g2012", "-Wall", "-I", "rtl/memory", "-I", "tb/common")
        if ($DumpWave) {
            $CompileArgs += "-DDUMP_WAVE"
        }
        $CompileArgs += @("-o", $OutVvp)
        $CompileArgs += $t.Sources

        & iverilog @CompileArgs
        if ($LASTEXITCODE -ne 0) {
            Write-Host "FAIL: Compile failed for $TestName"
            $Failed++
            continue
        }

        & vvp $OutVvp
        if ($LASTEXITCODE -ne 0) {
            Write-Host "FAIL: Simulation failed for $TestName (exit code $LASTEXITCODE)"
            $Failed++
            continue
        }

        $Passed++
    }

    Write-Host ""
    Write-Host "========================================"
    Write-Host "Task 3 Summary: $Passed passed, $Failed failed"
    Write-Host "========================================"

    if ($Failed -gt 0) {
        exit 1
    }
    exit 0
}
finally {
    Pop-Location
}
