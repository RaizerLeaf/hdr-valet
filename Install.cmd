@echo off
rem Installs HDR Valet: starts it now and every time you log in.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-HdrWatcher.ps1"
echo.
echo HDR Valet is running. Look for the HDR icon in the system tray (it may be under the ^ arrow).
pause
