@echo off
title Enterprise Drone Simulator (100% Local)
cd /d "%~dp0"

REM 1. Demarrer le backend local FastAPI + SQLite (100% hors-ligne, sans internet)
if exist "%~dp0backend\.venv\Scripts\python.exe" (
  echo Demarrage du backend local...
  start "EDS Local Backend" /min "%~dp0backend\START_BACKEND.bat"
)

REM 2. Demarrer le simulateur Godot 4.3
call "%~dp0godot_version\START_GODOT.bat"
