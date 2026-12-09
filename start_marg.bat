@echo off
setlocal
cd /d "%~dp0"

echo [MARG] Ensuring Python Flask backend is running on port 5000...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start_marg.ps1" %*
