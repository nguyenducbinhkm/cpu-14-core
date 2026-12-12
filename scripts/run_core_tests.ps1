$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$iverilog = Get-Command iverilog -ErrorAction Stop
$vvp = Get-Command vvp -ErrorAction Stop
$buildDir = Join-Path $repoRoot 'build'
New-Item -ItemType Directory -Path $buildDir -Force | Out-Null

function Invoke-Simulation {
    param(
        [string] $Top,
        [string] $Filelist
    )

    # Relative to the repository root: iverilog/vvp on Windows cannot open
    # absolute paths that contain non-ASCII characters (e.g. Vietnamese folders).
    $output = 'build/' + $Top + '.vvp'
    & $iverilog.Source -g2001 -I. -s $Top -o $output -f $Filelist
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }

    & $vvp.Source $output
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }
}

Invoke-Simulation -Top 'tb_alu' -Filelist 'filelists/tb_alu.f'
Invoke-Simulation -Top 'tb_regfile' -Filelist 'filelists/tb_regfile.f'
Invoke-Simulation -Top 'tb_imm_gen' -Filelist 'filelists/tb_imm_gen.f'
Invoke-Simulation -Top 'tb_control_unit' -Filelist 'filelists/tb_control_unit.f'
Invoke-Simulation -Top 'tb_hazard_unit' -Filelist 'filelists/tb_hazard_unit.f'
Invoke-Simulation -Top 'tb_core' -Filelist 'filelists/tb_core.f'

Write-Output 'All Task 1 core tests passed.'
