@echo off
rem Scripture Studio - NDI setup for YoloBox (Windows) - by David M / iStream Live
title Scripture Studio NDI setup
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ndi\ndi-windows.ps1" -Install
