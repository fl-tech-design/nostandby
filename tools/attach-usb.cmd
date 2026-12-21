@echo off
rem Wemos D1 Mini an WSL durchreichen (bind ist dauerhaft, attach nicht).
rem Doppelklick genuegt - der UAC-Dialog kommt automatisch.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0attach-usb.ps1"
if errorlevel 1 pause
