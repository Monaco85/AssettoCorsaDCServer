@echo off
rem Startet den Server. Die eigentliche Arbeit macht start.ps1 (Presets bereitstellen, Passwort, Start).
rem Preset waehlen: data\preset.txt. Passwort: data\passwort.txt. Siehe README.
rem "start.bat nopause" schliesst das Fenster am Ende nicht mit pause (fuer die Autostart-Aufgabe).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1"
if /i not "%~1"=="nopause" pause
