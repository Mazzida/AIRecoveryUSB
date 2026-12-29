@echo off
title Codex Recovery USB Builder
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build-CodexUSB.ps1"
echo.
pause
