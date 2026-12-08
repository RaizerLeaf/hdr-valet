@echo off
rem Removes HDR Valet: stops it and removes the login task and Start menu entry. Your files stay in this folder.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-HdrWatcher.ps1" -Uninstall
pause
