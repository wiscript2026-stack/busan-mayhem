@echo off
setlocal
set "sampleEditor=%UE_ROOT%\Engine\Binaries\Win64\UnrealEditor.exe"
if not exist "%sampleEditor%" set "sampleEditor=D:\Epic Games\UE_5.9\Engine\Binaries\Win64\UnrealEditor.exe"
if not exist "%sampleEditor%" set "sampleEditor=%ProgramFiles%\Epic Games\UE_5.9\Engine\Binaries\Win64\UnrealEditor.exe"
if not exist "%sampleEditor%" (
    echo Set UE_ROOT to your Unreal Engine 5.9 installation.
    pause
    exit /b 1
)
set "studyMode="
if /I "%~1"=="Motions" set "studyMode=-CitizenMotion"
start "Busan Mayhem - Photographer" "%sampleEditor%" "%~dp0..\BusanMayhem.uproject" "/Engine/Maps/Entry?game=/Script/BusanMayhem.BusanCitizenSampleMode" -game -fullscreen -ResX=1920 -ResY=1080 -ForceRes -nosplash -nosound -NoScreenMessages %studyMode%
