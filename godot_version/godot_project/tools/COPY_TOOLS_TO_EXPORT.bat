@echo off
REM Copie le dossier tools\ (rcplus_xbox.exe, rcplus_xbox.py, platform-tools\) à côté de l'exécutable exporté.
REM Usage : COPY_TOOLS_TO_EXPORT.bat "C:\chemin\vers\dossier_export"
if "%~1"=="" (
  echo Usage: %~nx0 "C:\chemin\vers\dossier_export"
  exit /b 1
)
set SRC=%~dp0
set DST=%~1\tools
if not exist "%DST%" mkdir "%DST%"
xcopy /E /I /Y "%SRC%*" "%DST%\"
echo Dossier tools copie dans "%DST%"
