@echo off
setlocal
set "map=/Engine/Maps/Entry?game=/Script/BusanMayhem.BusanCitizenSampleMode"
set "flags=-CitizenPair -fullscreen -ResX=1920 -ResY=1080 -ForceRes -nosplash -nosound -NoScreenMessages"
if /I "%~1"=="Minjun" set "flags=%flags% -CitizenFocus=Minjun"
if /I "%~1"=="Visitor" set "flags=%flags% -CitizenFocus=Runner"
if /I "%~1"=="Activities" set "flags=%flags% -CitizenActivities"
set "game=%~dp0..\Saved\WindowsBuild\BusanMayhem.exe"
if exist "%game%" if /I not "%~1"=="Editor" (
    start "Busan Mayhem - Citizens" "%game%" "%map%" %flags%
    exit /b
)
set "editor=%UE_ROOT%\Engine\Binaries\Win64\UnrealEditor.exe"
if not exist "%editor%" set "editor=D:\Epic Games\UE_5.9\Engine\Binaries\Win64\UnrealEditor.exe"
if not exist "%editor%" set "editor=%ProgramFiles%\Epic Games\UE_5.9\Engine\Binaries\Win64\UnrealEditor.exe"
if not exist "%editor%" (
    echo Build the game or set UE_ROOT to Unreal Engine 5.9.
    pause
    exit /b 1
)
start "Busan Mayhem - Citizens" "%editor%" "%~dp0..\BusanMayhem.uproject" "%map%" -game %flags%
