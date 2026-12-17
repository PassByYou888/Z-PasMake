@echo off
rem ===========================================================================
rem Z-PasMake build driver (Windows command prompt).
rem
rem   make.cmd [all ^| cli ^| gui ^| delphi ^| gen ^| doctor ^| clean]
rem
rem   all     build the CLI (Lazarus/FPC) and the GUI (Lazarus/LCL); default
rem   cli     build cli\pmmake.lpi     -> %%PMMAKE_OUT%%\bin\pmmake.exe
rem   gui     build gui\pmmake_gui.lpi -> %%PMMAKE_OUT%%\bin\pmmake_gui.exe
rem   delphi  build cli\pmmake.dproj   -> %%PMMAKE_OUT%%\bin\delphi\pmmake.exe
rem   gen     run the built pmmake.exe on pmmake.script to rewrite the
rem           project files that live in the repository
rem   doctor  print the toolchain report (pmmake --doctor)
rem   clean   delete %%PMMAKE_OUT%%
rem
rem All compiler intermediates and executables are written below PMMAKE_OUT
rem (default C:\Temp\Z-PasMake) so the source tree stays clean.  Every path
rem used by this script is relative to the repository root (%~dp0); only the
rem external tools and the output root can be overridden from the environment:
rem
rem   PMMAKE_OUT      output root            (default C:\Temp\Z-PasMake)
rem   LAZBUILD        path to lazbuild.exe   (default: found on PATH, else C:\lazarus\lazbuild.exe)
rem   DELPHI_BDS      Delphi Studio folder   (default C:\Program Files (x86)\Embarcadero\Studio\37.0)
rem   MSBUILD_EXE     path to MSBuild.exe    (default: found on PATH, else VS2022)
rem
rem The .lpi files carry a Release build mode, so --bm=Release is used; the
rem -FU / -FE options only redirect the output directories and never change
rem what is compiled.
rem ===========================================================================
setlocal EnableExtensions

set "ROOT=%~dp0"
if not defined PMMAKE_OUT set "PMMAKE_OUT=C:\Temp\Z-PasMake"

set "TARGET=%~1"
if "%TARGET%"=="" set "TARGET=all"

if /i "%TARGET%"=="clean" goto :clean
if /i "%TARGET%"=="doctor" goto :doctor
if /i "%TARGET%"=="gen" goto :gen
if /i "%TARGET%"=="cli" goto :cli
if /i "%TARGET%"=="gui" goto :gui
if /i "%TARGET%"=="delphi" goto :delphi
if /i "%TARGET%"=="all" goto :all
echo error: unknown target "%TARGET%"
echo usage: make.cmd [all ^| cli ^| gui ^| delphi ^| gen ^| doctor ^| clean]
exit /b 2

:all
call :build_cli || exit /b 1
call :build_gui || exit /b 1
echo.
echo Build finished: CLI and GUI are in "%PMMAKE_OUT%\bin".
exit /b 0

:cli
call :build_cli || exit /b 1
exit /b 0

:gui
call :build_gui || exit /b 1
exit /b 0

:delphi
call :build_delphi || exit /b 1
exit /b 0

:gen
if not exist "%PMMAKE_OUT%\bin\pmmake.exe" (
  echo error: "%PMMAKE_OUT%\bin\pmmake.exe" not found - run "make.cmd cli" first.
  exit /b 1
)
pushd "%ROOT%"
"%PMMAKE_OUT%\bin\pmmake.exe" pmmake.script
set "RC=%ERRORLEVEL%"
popd
exit /b %RC%

:doctor
if not exist "%PMMAKE_OUT%\bin\pmmake.exe" (
  echo error: "%PMMAKE_OUT%\bin\pmmake.exe" not found - run "make.cmd cli" first.
  exit /b 1
)
"%PMMAKE_OUT%\bin\pmmake.exe" --doctor
exit /b %ERRORLEVEL%

:clean
if exist "%PMMAKE_OUT%" rmdir /s /q "%PMMAKE_OUT%"
echo Cleaned "%PMMAKE_OUT%".
exit /b 0

rem ---------------------------------------------------------------------------
rem :build_cli - Lazarus / FPC console build
rem ---------------------------------------------------------------------------
:build_cli
call :find_lazbuild || exit /b 1
if not exist "%PMMAKE_OUT%\cli\units" mkdir "%PMMAKE_OUT%\cli\units"
if not exist "%PMMAKE_OUT%\bin"      mkdir "%PMMAKE_OUT%\bin"
echo [cli] lazbuild cli\pmmake.lpi (Release)
"%LAZBUILD%" "%ROOT%cli\pmmake.lpi" --bm=Release "--opt=-FU%PMMAKE_OUT%\cli\units" "--opt=-FE%PMMAKE_OUT%\bin"
if errorlevel 1 (
  echo error: CLI build failed
  exit /b 1
)
exit /b 0

rem ---------------------------------------------------------------------------
rem :build_gui - Lazarus / LCL window build
rem ---------------------------------------------------------------------------
:build_gui
call :find_lazbuild || exit /b 1
if not exist "%PMMAKE_OUT%\gui\units" mkdir "%PMMAKE_OUT%\gui\units"
if not exist "%PMMAKE_OUT%\bin"      mkdir "%PMMAKE_OUT%\bin"
echo [gui] lazbuild gui\pmmake_gui.lpi (Release)
"%LAZBUILD%" "%ROOT%gui\pmmake_gui.lpi" --bm=Release "--opt=-FU%PMMAKE_OUT%\gui\units" "--opt=-FE%PMMAKE_OUT%\bin"
if errorlevel 1 (
  echo error: GUI build failed
  exit /b 1
)
exit /b 0

rem ---------------------------------------------------------------------------
rem :build_delphi - Delphi (Win64) console build through msbuild
rem ---------------------------------------------------------------------------
:build_delphi
if not defined DELPHI_BDS set "DELPHI_BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0"
if not exist "%DELPHI_BDS%\bin\rsvars.bat" (
  echo error: rsvars.bat not found under "%DELPHI_BDS%" - set DELPHI_BDS
  exit /b 1
)
if not defined MSBUILD_EXE call :find_msbuild
if not defined MSBUILD_EXE (
  echo error: MSBuild.exe not found - set MSBUILD_EXE
  exit /b 1
)
if not exist "%PMMAKE_OUT%\delphi\dcu" mkdir "%PMMAKE_OUT%\delphi\dcu"
if not exist "%PMMAKE_OUT%\bin\delphi" mkdir "%PMMAKE_OUT%\bin\delphi"
echo [delphi] msbuild cli\pmmake.dproj (Release, Win64)
call "%DELPHI_BDS%\bin\rsvars.bat" >nul
"%MSBUILD_EXE%" "%ROOT%cli\pmmake.dproj" /t:Build /p:Config=Release /p:Platform=Win64 ^
  /p:DCC_DcuOutput="%PMMAKE_OUT%\delphi\dcu" /p:DCC_ExeOutput="%PMMAKE_OUT%\bin\delphi" ^
  /nologo /v:minimal
if errorlevel 1 (
  echo error: Delphi CLI build failed
  exit /b 1
)
exit /b 0

rem ---------------------------------------------------------------------------
rem helper lookups
rem ---------------------------------------------------------------------------
:find_lazbuild
if defined LAZBUILD exit /b 0
for %%I in (lazbuild.exe) do set "LAZBUILD=%%~$PATH:I"
if not defined LAZBUILD if exist "C:\lazarus\lazbuild.exe" set "LAZBUILD=C:\lazarus\lazbuild.exe"
if not defined LAZBUILD (
  echo error: lazbuild.exe not found - add it to PATH or set LAZBUILD
  exit /b 1
)
exit /b 0

:find_msbuild
for %%I in (msbuild.exe) do set "MSBUILD_EXE=%%~$PATH:I"
if defined MSBUILD_EXE exit /b 0
for %%E in (BuildTools Professional Enterprise Community) do (
  if not defined MSBUILD_EXE if exist "C:\Program Files\Microsoft Visual Studio\2022\%%E\MSBuild\Current\Bin\MSBuild.exe" (
    set "MSBUILD_EXE=C:\Program Files\Microsoft Visual Studio\2022\%%E\MSBuild\Current\Bin\MSBuild.exe"
  )
)
exit /b 0