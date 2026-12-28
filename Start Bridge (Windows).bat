@echo off
rem Scripture Studio Bridge for Windows - by David M / iStream Live (istreamlive.net)
rem Needed for vMix pictures, Ecamm-style browser overlays, NDI through OBS,
rem and to keep songs and pictures saved in a file.
title Scripture Studio Bridge
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0bridge.ps1" -Open
if errorlevel 1 pause
