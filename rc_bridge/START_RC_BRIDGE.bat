@echo off
title RC Bridge - DJI RC Plus
cd /d "%~dp0"
python rc_bridge.py %*
if errorlevel 1 pause
