@echo off
rem Builds and runs the example, then checks it with IWYU.
rem Usage: run.bat [preset]
setlocal
cd /d "%~dp0"
set "PRESET=%~1"
if not defined PRESET set "PRESET=windows"
cmake --preset %PRESET% || goto end
cmake --build build/%PRESET% || goto end
echo.
build\%PRESET%\app.exe
echo.
cmake --build build/%PRESET% --target iwyu
echo.
echo IWYU target exit code: %errorlevel%   (0 = clean, otherwise findings)
:end
if not defined NOPAUSE pause
