@echo off
title Enterprise Drone Simulator (Godot 4.3 Hors Ligne)
cd /d "%~dp0"
set GODOT_EXE=%~dp0tools\godot\Godot_v4.3-stable_win64.exe
if exist "%GODOT_EXE%" (
  echo Lancement du simulateur Godot 4.3...
  start "" "%GODOT_EXE%" --path "%~dp0godot_project"
) else (
  echo ERREUR: Godot introuvable dans tools\godot\
  echo Si un message indique VCRUNTIME140.dll manquant, installez redist\vc_redist.x64.exe
  pause
)
