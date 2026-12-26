@echo off
title LMOxide server
cd /d "%~dp0"
if not exist lmoxide.toml ( echo Run "Play LMO.bat" once first - it writes lmoxide.toml. & pause & exit /b )
lmoxide.exe --config lmoxide.toml
pause
