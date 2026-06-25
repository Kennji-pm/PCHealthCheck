@echo off
chcp 65001 >nul
title PC Health Check - All in One

:: --- Kiem tra va tu xin quyen Administrator ---
net session >nul 2>&1
if %errorLevel% == 0 (
    goto :run
) else (
    echo Dang yeu cau quyen Administrator, vui long bam YES tren popup UAC...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

:run
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0PC_Health_Check.ps1"
pause
