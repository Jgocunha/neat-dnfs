@echo off
:: Wrapped as a subroutine so the script's exit code is always the build's.
call :main %*
exit /b %ERRORLEVEL%

:main
setlocal EnableDelayedExpansion

set SCRIPT_DIR=%~dp0
set PROJECT_ROOT=%SCRIPT_DIR%..
set DEPS_DIR=%PROJECT_ROOT%\deps
set DNFC_RELEASE=%DEPS_DIR%\dnfc-install\release
set DNFC_DEBUG=%DEPS_DIR%\dnfc-install\debug
set DNFC_CONFIG_SUBDIR=share\dynamic-neural-field-composer
set DNFC_CONFIG=%DNFC_CONFIG_SUBDIR%\dynamic-neural-field-composer-config.cmake

:: setup.bat persists VCPKG_ROOT with setx, which only reaches shells opened afterwards,
:: so fall back to the location setup.bat installs vcpkg to when it holds a vcpkg.exe.
if not defined VCPKG_ROOT (
    if exist "C:\tools\vcpkg\vcpkg.exe" (
        set "VCPKG_ROOT=C:\tools\vcpkg"
        echo VCPKG_ROOT is not set; falling back to setup.bat's default install at C:\tools\vcpkg.
    ) else (
        echo ERROR: The environment variable VCPKG_ROOT is not set.
        echo Run scripts\setup.bat first to install all dependencies automatically.
        exit /b 1
    )
)

:: dynamic-neural-field-composer has to come from setup.bat's install. Without it, CMake
:: would quietly find any other copy on the machine, such as an old one under Program
:: Files, and fail with errors that do not say setup is the problem. The package config
:: file is checked, not just its folder: CMake ignores a _DIR without one and searches on.
if not exist "%DNFC_RELEASE%\%DNFC_CONFIG%" (
    echo ERROR: dynamic-neural-field-composer is not installed in %DNFC_RELEASE%.
    echo Run scripts\setup.bat first, and check that it finished without errors.
    exit /b 1
)
if not "%NEAT_DNFS_RELEASE_ONLY%"=="1" if not exist "%DNFC_DEBUG%\%DNFC_CONFIG%" (
    echo ERROR: dynamic-neural-field-composer Debug is not installed in %DNFC_DEBUG%.
    echo Run scripts\setup.bat first, or set NEAT_DNFS_RELEASE_ONLY=1 to build Release only.
    exit /b 1
)

set TREES="%PROJECT_ROOT%\build\x64-release"
if not "%NEAT_DNFS_RELEASE_ONLY%"=="1" set TREES=!TREES! "%PROJECT_ROOT%\build\x64-debug"

:: Pick the Visual Studio, load its x64 tools and point vcpkg at the same install, so the
:: project and its vcpkg ports are compiled by one toolset. See vs-env.bat for how it is
:: chosen: VS_INSTALL_PATH, VS_VERSION, a developer prompt, an existing tree, or the newest.
:: It runs before the generator reset below, which deletes the cache it reads a tree's
:: install from.
call "%SCRIPT_DIR%vs-env.bat" %TREES%
if errorlevel 1 exit /b 1

:: setup.bat records the toolset each dynamic-neural-field-composer install was built
:: with. Linking it with another one can fail (unresolved __std_* symbols), so stop early.
call :check_toolchain "%DNFC_RELEASE%"
if errorlevel 1 exit /b 1
if not "%NEAT_DNFS_RELEASE_ONLY%"=="1" call :check_toolchain "%DNFC_DEBUG%"
if errorlevel 1 exit /b 1

:: Trees configured by the earlier Visual Studio generator are reconfigured for Ninja.
:: Only CMake's own files go; vcpkg_installed stays, so the dependencies are not rebuilt
:: unless the compiler changed.
for %%T in (%TREES%) do call :reset_if_other_generator "%%~T"

:: Release. Ninja Multi-Config keeps the Visual Studio generator's layout
:: (build\x64-release\Release\...) and its --config flag.
call :build_tree Release "%PROJECT_ROOT%\build\x64-release" "%DNFC_RELEASE%"
if errorlevel 1 exit /b 1

if "%NEAT_DNFS_RELEASE_ONLY%"=="1" (
    echo NEAT_DNFS_RELEASE_ONLY=1, skipping Debug build.
    goto :done
)

call :build_tree Debug "%PROJECT_ROOT%\build\x64-debug" "%DNFC_DEBUG%"
if errorlevel 1 exit /b 1

:done
echo.
echo Build complete.
exit /b 0

:: dynamic-neural-field-composer_DIR points CMake at setup.bat's install directly, so no
:: other copy can be picked up in its place.
:build_tree
set "BUILD_CONFIG=%~1"
set "TREE=%~2"
set "DNFC_PREFIX=%~3"
cmake -G "Ninja Multi-Config" ^
    -S "%PROJECT_ROOT%" -B "!TREE!" ^
    -DCMAKE_TOOLCHAIN_FILE="!VCPKG_ROOT!/scripts/buildsystems/vcpkg.cmake" ^
    -DCMAKE_BUILD_TYPE=!BUILD_CONFIG! ^
    -DCMAKE_PREFIX_PATH="!DNFC_PREFIX!" ^
    -Ddynamic-neural-field-composer_DIR="!DNFC_PREFIX!\%DNFC_CONFIG_SUBDIR%" ^
    -DCMAKE_MAP_IMPORTED_CONFIG_MINSIZEREL=!BUILD_CONFIG! ^
    -DCMAKE_MAP_IMPORTED_CONFIG_RELWITHDEBINFO=!BUILD_CONFIG!
if errorlevel 1 (
    echo ERROR: CMake !BUILD_CONFIG! configure failed.
    exit /b 1
)
cmake --build "!TREE!" --config !BUILD_CONFIG! --parallel
if errorlevel 1 (
    echo ERROR: !BUILD_CONFIG! build failed.
    exit /b 1
)
exit /b 0

:: VCToolsInstallDir is only read through !...!: it is usually under "Program Files (x86)".
:check_toolchain
set "BUILT_WITH="
if exist "%~1\.toolchain" set /p BUILT_WITH=<"%~1\.toolchain"
if /i "!BUILT_WITH!"=="!VCToolsInstallDir!" exit /b 0
if not defined BUILT_WITH set "BUILT_WITH=unknown, setup.bat predates the check"
echo ERROR: %~1 was built with another Visual Studio toolset.
echo     built with: !BUILT_WITH!
echo     selected:   !VCToolsInstallDir!
echo   Run scripts\setup.bat to rebuild it with the selected one.
exit /b 1

:reset_if_other_generator
set "TREE=%~1"
if not exist "!TREE!\CMakeCache.txt" goto :eof
set "TREE_GENERATOR="
for /f "usebackq tokens=1,* delims==" %%A in (`findstr /b /c:"CMAKE_GENERATOR:" "!TREE!\CMakeCache.txt"`) do set "TREE_GENERATOR=%%B"
if "!TREE_GENERATOR!"=="Ninja Multi-Config" goto :eof
echo !TREE! was configured with the "!TREE_GENERATOR!" generator; reconfiguring it for Ninja Multi-Config.
del /q "!TREE!\CMakeCache.txt"
if exist "!TREE!\CMakeFiles" rmdir /s /q "!TREE!\CMakeFiles"
goto :eof
