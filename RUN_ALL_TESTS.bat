@echo off
title Enterprise Drone Simulator - Tests Locaux
cd /d "%~dp0"
set GODOT_CON=%~dp0godot_version\tools\godot\Godot_v4.3-stable_win64_console.exe
set PROJ=%~dp0godot_version\godot_project

echo === 1. Tests Godot Headless (100%% local) ===
for %%T in (test_simulation_clock test_motor_model test_6dof_dynamics test_aerodynamics test_sensor_suite test_battery_model test_training_engine test_e2e_release test_modular_architecture) do (
  echo.
  echo [RUN] %%T.gd
  "%GODOT_CON%" --headless --path "%PROJ%" --script res://tests/%%T.gd
  if errorlevel 1 (
    echo [ERREUR] %%T.gd a echoue!
    pause
    exit /b 1
  )
)

echo.
echo === 2. Tests Backend Python (100%% local) ===
"%~dp0backend\.venv\Scripts\python.exe" -m pytest "%~dp0backend\tests\test_backend_api.py" -v
if errorlevel 1 (
  echo [ERREUR] Tests backend echoues!
  pause
  exit /b 1
)

echo.
echo === TOUS LES TESTS LOCAUX ONT REUSSI ===
pause
