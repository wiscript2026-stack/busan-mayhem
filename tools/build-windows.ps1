[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root 'native'
$logs = Join-Path $root '.qa'
$dest = Join-Path $root 'Windows'
$output = Join-Path $dest 'BusanMayhem.exe'
$staging = Join-Path $logs 'BusanMayhem.exe'
if (-not $Godot) {
    $localEditor = Join-Path $root '.native-tools/Godot_v4.7.2-stable_win64_console.exe'
    if (Test-Path -LiteralPath $localEditor) {
        $Godot = $localEditor
    } else {
        $Godot = (Get-Command 'godot' -CommandType Application -ErrorAction Stop).Source
    }
}
New-Item -ItemType Directory -Force -Path $logs,$dest | Out-Null

function Invoke-BusanBuildStep {
    param([string]$Name, [string[]]$Options)
    $file = Join-Path $logs "$Name.log"
    Write-Output "Busan Mayhem | $Name"
    & $Godot --headless --path $project --log-file $file @Options | Out-Null
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $file)) {
        throw "Godot failed during $Name. See $file"
    }
    $report = Get-Content -LiteralPath $file -Raw
    if ($report -match '(?m)^(?:SCRIPT |SHADER )?ERROR:') {
        throw "Godot reported an error during $Name. See $file"
    }
    if ($Name -eq 'self-test') {
        if ($report -notmatch 'RESULT\s+\d+/\d+\s+failed=0') {
            throw "The integration test did not finish. See $file"
        }
        Write-Output $Matches[0]
    }
}

Invoke-BusanBuildStep 'import' @('--import')
Invoke-BusanBuildStep 'self-test' @('--fixed-fps', '60', '--quit-after', '7900', '--', '--self-test')
Invoke-BusanBuildStep 'credits' @('--script', (Join-Path $PSScriptRoot 'credits.gd'), '--', (Join-Path $dest 'THIRD_PARTY_NOTICES.txt'))
Invoke-BusanBuildStep 'export' @('--export-release', 'Windows Desktop', $staging.Replace('\','/'))
Move-Item -LiteralPath $staging -Destination $output -Force
Get-Item -LiteralPath $output | Select-Object FullName,Length
