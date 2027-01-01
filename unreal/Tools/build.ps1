[CmdletBinding()]
param(
    [string]$EngineRoot = $env:UE_ROOT,
    [switch]$Package,
    [switch]$Benchmark,
    [ValidateRange(0,2)][int]$Quality = 1,
    [string]$Archive,
    [string]$Godot=$env:GODOT,
    [string]$GodotProject
)

$ErrorActionPreference = 'Stop'
$projectDir = Split-Path -Parent $PSScriptRoot
$project = Join-Path $projectDir 'BusanMayhem.uproject'
if (-not $EngineRoot) {
    $locations = @('D:\Epic Games\UE_5.9', 'C:\Program Files\Epic Games\UE_5.9')
    $EngineRoot = $locations | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'Engine\Binaries\Win64\UnrealEditor-Cmd.exe') } | Select-Object -First 1
}
if (-not $EngineRoot) { throw 'UE 5.9 installation not found. Pass -EngineRoot with its installation directory.' }
if (-not $Archive) { $Archive = Join-Path $projectDir 'Saved\WindowsBuild' }
$batch = Join-Path $EngineRoot 'Engine\Build\BatchFiles'
$editor = Join-Path $EngineRoot 'Engine\Binaries\Win64\UnrealEditor-Cmd.exe'
if (-not (Test-Path -LiteralPath $editor)) { throw "UnrealEditor-Cmd.exe not found in $EngineRoot" }
$logs = Join-Path $projectDir 'Saved\Logs'
New-Item -ItemType Directory -Force -Path $logs | Out-Null

function Invoke-Step {
    param([string]$Tool, [string[]]$Arguments)
    & $Tool @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Tool exited with $LASTEXITCODE" }
}

Invoke-Step 'python' @((Join-Path $PSScriptRoot 'prepare_city.py'))
Invoke-Step 'python' @((Join-Path $PSScriptRoot 'test_city.py'))
Invoke-Step (Join-Path $batch 'Build.bat') @('BusanMayhemEditor','Win64','Development',"-Project=$project",'-WaitMutex')
$materialScript = Join-Path $PSScriptRoot 'materials.py'
Invoke-Step $editor @($project,'-run=pythonscript',"-script=$materialScript",'-AllowCommandletRendering','-unattended','-nop4','-nosplash',"-abslog=$logs\PrepareMaterials.log")
if (-not (Select-String -LiteralPath "$logs\PrepareMaterials.log" -SimpleMatch 'Busan materials ready' -Quiet)) { throw 'Material generation did not finish.' }
Invoke-Step $editor @($project,'-run=BusanBake','-unattended','-nop4','-nosplash',"-abslog=$logs\BakeCity.log")
if (-not (Select-String -LiteralPath "$logs\BakeCity.log" -SimpleMatch 'Busan bake ready' -Quiet)) { throw 'Static mesh bake did not finish.' }
$materialErrors = Select-String -LiteralPath "$logs\PrepareMaterials.log","$logs\BakeCity.log" -Pattern '/Game/Busan/Materials/.*Failed to compile Material|Failed to compile Material.*/Game/Busan/Materials/'
if ($materialErrors) { throw ($materialErrors.Line -join [Environment]::NewLine) }
Invoke-Step $editor @($project,'-game','-BusanCheck','-nullrhi','-nosound','-unattended','-nop4','-nosplash',"-abslog=$logs\GameplayCheck.log")
if (-not (Select-String -LiteralPath "$logs\GameplayCheck.log" -SimpleMatch 'BUSAN_CHECK done' -Quiet)) { throw 'Gameplay check did not finish.' }
Invoke-Step $editor @($project,'-game','-BusanPhysicsCheck','-UseFixedTimeStep','-FPS=60','-nullrhi','-nosound','-unattended','-nop4','-nosplash',"-abslog=$logs\PlayerPhysicsEditor.log")
if (-not (Select-String -LiteralPath "$logs\PlayerPhysicsEditor.log" -SimpleMatch 'BUSAN_PHYSICS done' -Quiet)) { throw 'Player physics check did not finish.' }
Invoke-Step $editor @($project,'-game','-BusanPlayCheck','-UseFixedTimeStep','-FPS=60','-nullrhi','-nosound','-unattended',"-abslog=$logs\UEPlayParityEditor.log")
if (-not (Select-String -LiteralPath "$logs\UEPlayParityEditor.log" -SimpleMatch 'BUSAN_PLAY done' -Quiet)) { throw 'Street and recoil check did not finish.' }

if ($Package) {
    Invoke-Step (Join-Path $batch 'RunUAT.bat') @('BuildCookRun',"-project=$project",'-platform=Win64','-clientconfig=Development','-build','-cook','-stage','-pak','-archive',"-archivedirectory=$Archive",'-nop4','-unattended','-utf8output')
    $game = Get-ChildItem -File -Recurse -LiteralPath $Archive -Filter 'BusanMayhem.exe' | Sort-Object { $_.FullName.Length } | Select-Object -First 1
    if (-not $game) { throw 'Packaged executable not found.' }
    Copy-Item -LiteralPath (Join-Path $projectDir 'CitizenSample\CITIZEN-NOTICES.txt') -Destination $game.DirectoryName -Force
    foreach ($notice in @('GIS-NOTICES.txt','ofl-kr.txt','ofl-barlow.txt')) {
        Copy-Item -LiteralPath (Join-Path $projectDir "Content\CityData\$notice") -Destination $game.DirectoryName -Force
    }
    $physicsLog = Join-Path $logs 'PlayerPhysicsPackaged.log'
    & $game.FullName -BusanPhysicsCheck -UseFixedTimeStep -FPS=60 -nullrhi -nosound -unattended "-abslog=$physicsLog" | Out-Null
    if ($LASTEXITCODE -ne 0 -or -not (Select-String -LiteralPath $physicsLog -SimpleMatch 'BUSAN_PHYSICS done' -Quiet)) {
        throw 'Packaged player physics check did not finish.'
    }
    if ($Godot) { & (Join-Path $PSScriptRoot 'check_play.ps1') -Godot $Godot -GodotProject $GodotProject -Game $game.FullName }
}
if ($Benchmark) {
    $benchLog = Join-Path $logs 'BusanBenchmark.log'
    $benchArgs = @('-BusanBench',"-BusanQuality=$Quality",'-windowed','-ResX=1920','-ResY=1080','-ForceRes','-NoVSync','-NoSound','-unattended',"-abslog=$benchLog")
    if ($Package) {
        & $game.FullName @benchArgs | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Packaged benchmark exited with $LASTEXITCODE" }
    } else {
        Invoke-Step $editor (@($project,'-game') + $benchArgs)
    }
    if (-not (Test-Path -LiteralPath $benchLog)) { throw 'Missing benchmark log.' }
    $result=Select-String -LiteralPath $benchLog -SimpleMatch 'BUSAN_BENCH'
    $result.Line
    if (-not ($result.Line -match 'BUSAN_BENCH done')) { throw 'The GPU benchmark did not finish.' }
}
