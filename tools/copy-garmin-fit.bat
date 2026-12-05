@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0copy-garmin-fit.ps1" %*
pause
