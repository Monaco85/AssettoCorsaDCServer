@echo off
rem Startet den Preset-Editor. Danach im Browser: http://localhost:8090 (im Heimnetz: http://IP-des-Heimservers:8090)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0web\editor.ps1" %*
pause
