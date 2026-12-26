[CmdletBinding()]
param(
    [string]$Godot=$env:GODOT,
    [string]$GodotProject,
    [string]$Game,
    [switch]$Render
)
$ErrorActionPreference='Stop'
$projectDir=Split-Path -Parent $PSScriptRoot
if (-not $GodotProject) { $GodotProject=Join-Path (Split-Path -Parent $projectDir) 'native' }
if (-not $Godot) { $Godot=(Get-Command godot -CommandType Application).Source }
if (-not $Game) { $Game=Join-Path $projectDir 'Saved/WindowsBuild/BusanMayhem.exe' }
if (-not (Test-Path -LiteralPath $Game)) { throw "Missing Windows game at $Game" }
$logs=Join-Path $projectDir 'Saved/Logs'
New-Item -ItemType Directory -Force $logs | Out-Null
$refLog=Join-Path $logs 'GodotPlayParity.log'
$gameLog=Join-Path $logs 'PackagedPlayParity.log'
if (-not (Test-Path -LiteralPath (Join-Path $GodotProject '.godot/imported'))) {
    & $Godot --headless --editor --path $GodotProject --import
    if ($LASTEXITCODE -ne 0) { throw 'Godot import failed.' }
}
$oracleMode=@('--headless')
$userArgs=@()
if ($Render) {
    $captures=Join-Path $projectDir 'Saved/StreetParity'
    $oracleMode=@('--resolution','1920x1080','--fullscreen')
    $userArgs=@('--',$captures)
}
& $Godot @oracleMode --fixed-fps 60 --path $GodotProject --log-file $refLog --script (Join-Path $PSScriptRoot 'check_play_parity.gd') @userArgs
if ($LASTEXITCODE -ne 0) { throw "Godot playback failed. See $refLog" }
$mode=@('-nullrhi','-nosound')
if ($Render) {
    $mode=@('-windowed','-ResX=1920','-ResY=1080','-ForceRes',"-BusanCaptureDir=$captures")
}
& $Game -BusanPlayCheck -UseFixedTimeStep -FPS=60 -unattended "-abslog=$gameLog" @mode | Out-Null
if ($LASTEXITCODE -ne 0) { throw "UE gameplay failed. See $gameLog" }
python (Join-Path $PSScriptRoot 'compare_play.py') $refLog $gameLog
if ($LASTEXITCODE -ne 0) { throw 'Godot and UE play results differ.' }
if ($Render) { & (Join-Path $PSScriptRoot 'compare_frames.ps1') -CaptureDir $captures }
