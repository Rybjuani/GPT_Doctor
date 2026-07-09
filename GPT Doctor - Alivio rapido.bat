@echo off
setlocal
title GPT Doctor - Alivio rapido
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0GPT_Doctor.ps1" -Mode Quick
pause
