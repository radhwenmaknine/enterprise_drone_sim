@echo off
title EDS Local Backend (127.0.0.1:8000)
cd /d "%~dp0"
set EDS_DATABASE_URL=sqlite:///./eds_local.sqlite3
"%~dp0.venv\Scripts\python.exe" -m uvicorn app.main:app --host 127.0.0.1 --port 8000
pause
