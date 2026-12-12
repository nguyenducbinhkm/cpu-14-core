param(
    [switch]$Trace,
    [switch]$DumpWave,
    [switch]$Performance
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $RepoRoot

try {
    foreach ($Tool in @("iverilog", "vvp")) {
        if (-not (Get-Command $Tool -ErrorAction SilentlyContinue)) {
            throw "Required simulator command '$Tool' was not found on PATH."
        }
    }

    $BuildDir = Join-Path $RepoRoot "build"
    $WavesDir = Join-Path $RepoRoot "waves"
    $TraceDir = Join-Path $RepoRoot "results\traces"
    $MetricsDir = Join-Path $RepoRoot "results\metrics"
    foreach ($Directory in @($BuildDir, $WavesDir, $TraceDir, $MetricsDir)) {
        if (-not (Test-Path $Directory)) {
            New-Item -ItemType Directory -Path $Directory | Out-Null
        }
    }

    $Program = "system_atomic_increment"
    $ImagePath = Join-Path $RepoRoot "programs\hex\core00\system_atomic_increment.hex"
    if (-not (Test-Path $ImagePath)) {
        throw "Instruction image not found: $ImagePath"
    }
    $ImageHash = (Get-FileHash -Path $ImagePath -Algorithm SHA256).Hash.ToLowerInvariant()
    $VersionOutput = & iverilog -V 2>&1
    $VersionLine = [string]($VersionOutput | Where-Object { $_ -match '^Icarus Verilog version ' } | Select-Object -First 1)
    if ([string]::IsNullOrWhiteSpace($VersionLine)) {
        $VersionLine = "IcarusVerilog_unknown"
    }
    $SimulatorId = ($VersionLine -replace '[^A-Za-z0-9._-]', '_')
    $Top = if ($Performance) { "tb_system_perf" } else { "tb_system_top" }
    $RunName = if ($Performance) { "system_atomic_increment_perf" } else { "system_atomic_increment" }
    # Paths passed to iverilog/vvp (including $fopen plusargs) stay relative to
    # the repository root: the Windows builds cannot open absolute paths that
    # contain non-ASCII characters.
    $OutputImage = "build/$Top.vvp"
    $MetricsFile = "results/metrics/$RunName.csv"
    $TraceFile = "results/traces/$RunName.csv"

    Write-Host "=== Compiling $Top (Icarus Verilog -g2001 -Wall) ==="
    $CompileArgs = @("-g2001", "-Wall", "-I", "rtl/memory", "-I", "tb/common")
    if ($DumpWave) {
        $CompileArgs += "-DDUMP_WAVE"
    }
    $CompileArgs += @("-s", $Top, "-o", $OutputImage, "-f", "filelists/tb_system.f")
    & iverilog @CompileArgs
    if ($LASTEXITCODE -ne 0) {
        throw "System compile failed with exit code $LASTEXITCODE"
    }

    $RunArgs = @(
        $OutputImage,
        "+METRICS",
        "+METRICS_FILE=$MetricsFile",
        "+PROGRAM=$Program",
        "+IMAGE_HASH=$ImageHash",
        "+SIM=$SimulatorId",
        "+CONFIG=cores14;K10;single_outstanding_bus;dmem4096;imem4096"
    )
    if ($Trace) {
        $RunArgs += @("+TRACE", "+TRACE_FILE=$TraceFile")
    }

    Write-Host "=== Running $Top ==="
    & vvp @RunArgs
    if ($LASTEXITCODE -ne 0) {
        throw "System simulation failed with exit code $LASTEXITCODE"
    }

    Write-Host "PASS: $Top"
    Write-Host "Metrics: $MetricsFile"
    if ($Trace) {
        Write-Host "Trace: $TraceFile"
    }
    if ($DumpWave) {
        Write-Host "Waveform: $(Join-Path $WavesDir 'system_top.vcd')"
    }
}
finally {
    Pop-Location
}
