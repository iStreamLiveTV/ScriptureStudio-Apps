@echo off
rem Scripture Studio - start everything for NDI (Windows) - by David M / iStream Live
rem 1) OBS hidden in the system tray, sending "Scripture Studio" over NDI
rem 2) the Bridge (local server) + the control panel in Chrome/Edge
title Scripture Studio NDI
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ndi\ndi-windows.ps1" -Start
if errorlevel 1 pause
