@echo on
:: Build AsterBridge for Windows 64 bits (sequential), adapted from the build.bat
:: of the conda-forge code_aster recipe (BSD-3-Clause, see LICENSE-conda-forge.txt)
:: for a pixi environment instead of conda-build.
::
:: Usage, from the repository root:
::   pixi run --manifest-path asterbridge\windows\pixi.toml -e build build
::   pixi run --manifest-path asterbridge\windows\pixi.toml -e build test
::   pixi run --manifest-path asterbridge\windows\pixi.toml -e build package
:: or "asterbridge\windows\build.bat [tests|package]" inside that environment:
::   (none)   patches the sources, builds and installs into the environment;
::   tests    runs the AsterBridge testcases, then the "submit" list;
::   package  assembles the distribution: AsterBridge-<version>-win64.zip and, when
::            the WiX tool is installed, the per-user MSI (dist\ of the worktree).
::
:: The patches are applied to a separate worktree (ASTERBRIDGE_WIN_SRC, by
:: default ..\asterbridge-win next to the repository) refreshed from HEAD, so
:: that the development tree stays unchanged. code_aster is installed into the
:: environment (%CONDA_PREFIX%\Library), like the conda-forge package.
setlocal enabledelayedexpansion

if not defined CONDA_PREFIX (
  echo error: run this script inside the pixi environment of asterbridge\windows
  exit /b 1
)

set "HERE=%~dp0"
set "HERE=%HERE:~0,-1%"
for %%i in ("%HERE%\..\..") do set "REPO=%%~fi"
if not defined ASTERBRIDGE_WIN_SRC (
  for %%i in ("%REPO%\..\asterbridge-win") do set "ASTERBRIDGE_WIN_SRC=%%~fi"
)

:: variables that conda-build defines for the recipe
set "PREFIX=%CONDA_PREFIX%"
set "LIBRARY_PREFIX=%CONDA_PREFIX%\Library"
set "BUILD_PREFIX=%CONDA_PREFIX%"
set "SP_DIR=%CONDA_PREFIX%\Lib\site-packages"
set "SRC_DIR=%ASTERBRIDGE_WIN_SRC%"
set "RECIPE_DIR=%HERE%\config"
set "PYTHON=%CONDA_PREFIX%\python.exe"
if not defined CPU_COUNT set "CPU_COUNT=%NUMBER_OF_PROCESSORS%"
:: code_aster base of AsterBridge (asterbridge\README.md)
set "PKG_VERSION=18.1.18"

set "SNAPSHOT=%SRC_DIR%\build\prefix_before_install.txt"
set "DIST=%SRC_DIR%\dist\AsterBridge-%PKG_VERSION%-win64"

if /i "%~1"=="tests" goto :tests
if /i "%~1"=="package" goto :package

:: ---------------------------------------------------------------- sources
for /f "usebackq delims=" %%i in (`git -C "%REPO%" rev-parse HEAD`) do set "HEAD_SHA=%%i"
if not defined HEAD_SHA exit /b 1
if not exist "%SRC_DIR%\.git" (
  git -C "%REPO%" worktree add --detach "%SRC_DIR%" %HEAD_SHA%
  if errorlevel 1 exit /b 1
) else (
  git -C "%SRC_DIR%" checkout --detach --force %HEAD_SHA%
  if errorlevel 1 exit /b 1
  :: the build directory is ignored by git and kept for incremental builds
  git -C "%SRC_DIR%" clean -fdq
  if errorlevel 1 exit /b 1
)
for %%p in (make_shared_use_env_FC_fallback numpy_py313_compat windows_msvc_ifx windows_catalo_no_sh msvc_portable_detection run_aster_spaces) do (
  git -C "%SRC_DIR%" apply --whitespace=nowarn "%HERE%\patches\%%p.patch"
  if errorlevel 1 (
    echo error: patch %%p does not apply on HEAD
    exit /b 1
  )
)
pushd "%SRC_DIR%"
python "%HERE%\config\update_version.py"
if errorlevel 1 exit /b 1

:: ---------------------------------------------------------------- toolchain
set CONFIG_PARAMETERS_addmem=5000

:: ifx for Fortran, clang-cl for C/C++ (MSVC ABI)
set FC=ifx.exe
set CC=clang-cl.exe
set CXX=clang-cl.exe

set ASTER_PLATFORM_MSVC64=1
set ASTER_PLATFORM_WINDOWS=1

set "LIB_ROOT=%LIBRARY_PREFIX:\=/%"
set "PREF_ROOT=%PREFIX:\=/%"
set "MKLROOT=%LIB_ROOT%"

set "LIBPATH_HDF5=%LIB_ROOT%/lib"
set "INCLUDES_HDF5=%LIB_ROOT%/include"
set "LIBPATH_MED=%LIB_ROOT%/lib"
set "INCLUDES_MED=%LIB_ROOT%/include"
set "LIBPATH_METIS=%LIB_ROOT%/lib"
set "INCLUDES_METIS=%LIB_ROOT%/include"
set "LIBPATH_MUMPS=%LIB_ROOT%/lib"
set "INCLUDES_MUMPS=%LIB_ROOT%/include %LIB_ROOT%/include/mumps_seq"
set "LIBPATH_SCOTCH=%LIB_ROOT%/lib"
set "INCLUDES_SCOTCH=%LIB_ROOT%/include"
set "LIBPATH_MGIS=%LIB_ROOT%/bin"
set "INCLUDES_MGIS=%LIB_ROOT%/include"
set "TFELHOME=%LIB_ROOT%"

:: /MD: dynamic CRT; /FS: parallel writes to the shared .pdb; C++20 for MGIS std::span
set "CFLAGS=%CFLAGS% /FS /MD"
set "CXXFLAGS=/std:c++20 /EHs /permissive- /MD /FS"

:: Fortran flags of the conda-forge recipe, explained there: 64-bit default
:: integers and reals (ASTER_INT8), logical(kind=1) values 0/1 as read by the
:: C++ bool (/fpscomp:logicals), automatic arrays on the heap (/heap-arrays:0),
:: floating point traps set by code_aster itself (/fpe:3 with safe
:: speculation), recursive locals as with OpenMP on Linux (/recursive).
set "FCFLAGS=%FCFLAGS% /fpp /integer-size:64 /real-size:64 /MD /names:lowercase /assume:underscore /assume:nobscc /fpscomp:logicals /heap-arrays:0 /fpe:3 /Qfp-speculation:safe /recursive /traceback /nologo"

set "LDFLAGS=%LDFLAGS% /LIBPATH:%LIB_ROOT%/lib /LIBPATH:%LIB_ROOT%/bin /LIBPATH:%PREF_ROOT%/libs"
set "LDFLAGS=%LDFLAGS% mkl_intel_lp64_dll.lib mkl_intel_thread_dll.lib mkl_core_dll.lib libiomp5md.lib"
:: mpiseq is built into mumps_common on Windows
set "LDFLAGS=%LDFLAGS% mumps_common.lib dmumps.lib smumps.lib cmumps.lib zmumps.lib pord.lib"
set "LDFLAGS=%LDFLAGS% esmumps.lib scotch.lib scotcherr.lib scotcherrexit.lib metis.lib"
set "LDFLAGS=%LDFLAGS% med.lib medC.lib medfwrap.lib medimport.lib"

:: no quote at the start of the command: cmd /c would strip it with the last one
for /f "usebackq delims=" %%i in (`python -c "import pathlib, sysconfig; print(pathlib.Path(sysconfig.get_path('include')).as_posix())"`) do set "PY_INCLUDE_DIR=%%i"
if not defined PY_INCLUDE_DIR exit /b 1
set "INCLUDES_BIBC=%PREF_ROOT%/include %PY_INCLUDE_DIR% %SRC_DIR:\=/%/bibfor/include %INCLUDES_BIBC%"
set "DEFINES=H5_BUILT_AS_DYNAMIC_LIB _CRT_SECURE_NO_WARNINGS _SCL_SECURE_NO_WARNINGS WIN32_LEAN_AND_MEAN ASTER_PLATFORM_MSVC64 ASTER_INT8"
set "DEFINES=%DEFINES% PYBIND11_NO_ASSERT_GIL_HELD_INCREF_DECREF"

:: config/ifort.py takes the activated ifx environment
set "CONDA_BUILD_INTEL_FORTRAN=1"
set "PATH=%BUILD_PREFIX%\Library\bin\compiler;%PATH%"
set "LIB=%BUILD_PREFIX%\Library\lib;%LIB%"
set "INCLUDE=%BUILD_PREFIX%\opt\compiler\include\intel64;%INCLUDE%"
set "INCLUDE=%PY_INCLUDE_DIR:/=\%;%INCLUDE%"

:: ---------------------------------------------------------------- build
:: the waf of the source tree (waf.engine), run by the environment's Python
"%PYTHON%" waf.engine configure ^
  --safe ^
  --check-fortran-compiler=ifort ^
  --med-libs="med medC medfwrap medimport" ^
  --prefix="%LIB_ROOT%" ^
  --out="%SRC_DIR%/build" ^
  --libdir="%LIBRARY_PREFIX%/lib" ^
  --bindir="%LIBRARY_PREFIX%/bin" ^
  --site-packages="%SP_DIR%" ^
  --disable-aster-subdir ^
  --enable-med ^
  --enable-hdf5 ^
  --enable-mumps ^
  --enable-metis ^
  --enable-scotch ^
  --enable-mfront ^
  --disable-mpi ^
  --enable-openmp ^
  --disable-petsc ^
  --maths-libs=auto ^
  --msvc-entry ^
  --without-hg ^
  --without-repo
if errorlevel 1 (
  type "%SRC_DIR%\build\config.log"
  exit /b 1
)

:: files of the environment before the first installation, to tell the files
:: installed by waf from the environment's own (package.py)
if not exist "%SNAPSHOT%" (
  if exist "%SP_DIR%\code_aster" (
    echo error: code_aster is already installed in %PREFIX% without the list of
    echo the files that preceded it: recreate the environment to package it
    exit /b 1
  )
  "%PYTHON%" "%HERE%\config\package.py" snapshot "%PREFIX%" "%SNAPSHOT%"
  if errorlevel 1 exit /b 1
)

:: clang-cl runs out of memory on the pybind11 bindings beyond about 8 jobs
set /a JOBS=%CPU_COUNT%
if %JOBS% GTR 8 set JOBS=8

"%PYTHON%" waf.engine install -j %JOBS%
if errorlevel 1 exit /b 1
popd
exit /b 0

:: ---------------------------------------------------------------- package
:package
if not exist "%SNAPSHOT%" (
  echo error: build first, %SNAPSHOT% is missing
  exit /b 1
)
:: the runtime environment, solved with the build one (same versions)
pixi install --manifest-path "%HERE%\pixi.toml" --environment runtime
if errorlevel 1 exit /b 1
"%PYTHON%" "%HERE%\config\package.py" assemble "%PREFIX%" "%SNAPSHOT%" "%HERE%\.pixi\envs\runtime" "%DIST%" %PKG_VERSION%
if errorlevel 1 exit /b 1
where wix >nul 2>nul
if errorlevel 1 (
  echo WiX is not installed: "dotnet tool install --global wix" to build the MSI
  exit /b 0
)
wix build -arch x64 -sice ICE38 -sice ICE64 -sice ICE91 -bindpath "%DIST%" -out "%DIST%.msi" "%DIST%.wxs"
if errorlevel 1 exit /b 1
exit /b 0

:: ---------------------------------------------------------------- tests
:tests
:: the AsterBridge testcases first, if the source tree has them, then the
:: "submit" selection of code_aster
if not exist "%HERE%\..\..\astest\abri*.comm" goto :tests_submit
if not defined ASTER_TESTS_REGEX set "ASTER_TESTS_REGEX=^abri"
python "%HERE%\config\run_win_testcases.py"
if errorlevel 1 exit /b 1
:tests_submit
set "ASTER_TESTS_REGEX="
set "ASTER_BUILD_TESTS=submit"
python "%HERE%\config\run_win_testcases.py"
if errorlevel 1 exit /b 1
exit /b 0
