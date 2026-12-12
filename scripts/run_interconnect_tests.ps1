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

    Write-Host "=== Task 2: RTL Lint (iverilog -g2001 -Wall) ==="
    # Paths passed to iverilog/vvp stay relative to the repository root: the
    # Windows builds cannot open absolute paths containing non-ASCII characters.
    $LintOut = "build/rtl_interconnect_lint.vvp"
    & iverilog -g2001 -Wall -I rtl/memory -o $LintOut -f filelists/rtl_interconnect.f
    if ($LASTEXITCODE -ne 0) {
        Write-Error "RTL lint/compile failed with exit code $LASTEXITCODE"
        exit 1
    }
    Write-Host "PASS: RTL lint clean"

    $Tests = @(
        @{ Name = "tb_arbiter_rr14"; File = "tb/unit/tb_arbiter_rr14.v" },
        @{ Name = "tb_memory";       File = "tb/unit/tb_memory.v" },
        @{ Name = "tb_bus_ctrl";     File = "tb/unit/tb_bus_ctrl.v" },
        @{ Name = "tb_interconnect"; File = "tb/integration/tb_interconnect.v" }
    )

    $Passed = 0
    $Failed = 0

    foreach ($t in $Tests) {
        $TestName = $t.Name
        $TestFile = $t.File
        $OutVvp   = "build/$TestName.vvp"

        Write-Host ""
        Write-Host "=== Running $TestName ==="

        $CompileArgs = @("-g2001", "-Wall", "-I", "rtl/memory", "-I", "tb/common")
        if ($DumpWave) {
            $CompileArgs += "-DDUMP_WAVE"
        }
        $CompileArgs += @("-o", $OutVvp, "-f", "filelists/rtl_interconnect.f", $TestFile)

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
    Write-Host "Task 2 Summary: $Passed passed, $Failed failed"
    Write-Host "========================================"

    if ($Failed -gt 0) {
        exit 1
    }
    exit 0
}
finally {
    Pop-Location
}
