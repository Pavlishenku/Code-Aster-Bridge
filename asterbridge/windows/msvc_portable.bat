@echo off
:: Use a portable copy of MSVC and of the Windows SDK (portable-msvc.py) for the
:: build of AsterBridge, on a machine without Visual Studio and without
:: administrator rights (asterbridge\doc\construction_windows_sans_admin.md).
::
:: Usage, from the repository root, in the console that will run pixi:
::   call asterbridge\windows\msvc_portable.bat C:\ab\msvc
::
:: The activation of the conda-forge package vs2022_win-64 looks for Visual Studio
:: with vswhere, then in "%ProgramFiles(x86)%\Microsoft Visual Studio\2022", and
:: calls VC\Auxiliary\Build\vcvars64.bat there. This script gives the portable copy
:: that layout (junction, no administrator rights needed) and points
:: ProgramFiles(x86) to it, for this console only.
if "%~1"=="" (
  echo usage: call %~nx0 ^<folder of the portable MSVC^>
  exit /b 1
)
set "_ABM=%~f1"
if not exist "%_ABM%\setup_x64.bat" (
  echo error: %_ABM%\setup_x64.bat not found, run portable-msvc.py first
  exit /b 1
)
set "_ABV="
for /d %%i in ("%_ABM%\VC\Tools\MSVC\*") do set "_ABV=%%~nxi"
if not defined _ABV (
  echo error: no compiler under %_ABM%\VC\Tools\MSVC
  exit /b 1
)
if not exist "%_ABM%\VC\Auxiliary\Build" mkdir "%_ABM%\VC\Auxiliary\Build"
>"%_ABM%\VC\Auxiliary\Build\Microsoft.VCToolsVersion.default.txt" echo %_ABV%
>"%_ABM%\VC\Auxiliary\Build\vcvars64.bat" echo @call "%%~dp0..\..\..\setup_x64.bat"
set "_ABP=%_ABM%\pf"
if not exist "%_ABP%\Microsoft Visual Studio\2022" mkdir "%_ABP%\Microsoft Visual Studio\2022"
if not exist "%_ABP%\Microsoft Visual Studio\2022\BuildTools" (
  mklink /J "%_ABP%\Microsoft Visual Studio\2022\BuildTools" "%_ABM%"
  if errorlevel 1 exit /b 1
)
set "ProgramFiles(x86)=%_ABP%"
echo MSVC %_ABV% of %_ABM% ready for pixi in this console
set "_ABM="
set "_ABV="
set "_ABP="
exit /b 0
