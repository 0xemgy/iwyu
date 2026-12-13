@echo off
rem Runs IWYU on every example. Only prints suggestions, changes no files.
setlocal
cd /d "%~dp0"
set "IWYU=%~dp0..\include-what-you-use.exe"
for %%F in (01_module\module.c 02_transitive\main.c 03_forward_declaration\driver.c 04_pragma_keep\main.c 05_cpp\main.cpp) do (
  echo.
  echo ================ %%F ================
  "%IWYU%" %%F
)
if not defined NOPAUSE pause
