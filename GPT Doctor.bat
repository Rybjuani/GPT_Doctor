@echo off
setlocal
title GPT Doctor
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0GPT_Doctor.ps1"
pause
