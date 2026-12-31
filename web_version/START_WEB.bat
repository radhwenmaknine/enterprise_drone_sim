@echo off
title Enterprise Drone Simulator (Version Web Hors Ligne)
cd /d "%~dp0"
set PORTABLE_NODE=%~dp0tools\node\node.exe
if exist "%PORTABLE_NODE%" (
  echo Demarrage du serveur local hors ligne (Node.js portable) sur http://127.0.0.1:8080 ...
  start "" "http://127.0.0.1:8080/"
  "%PORTABLE_NODE%" server.js
  goto :end
)
where node >nul 2>nul
if %errorlevel%==0 (
  echo Demarrage du serveur local hors ligne sur http://127.0.0.1:8080 ...
  start "" "http://127.0.0.1:8080/"
  node server.js
) else (
  echo Node.js introuvable - ouverture directe de index.html...
  start "" "index.html"
)
:end
