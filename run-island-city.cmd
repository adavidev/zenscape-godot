@echo off
cd /d "%~dp0"
python tools\play.py studies/island_city.tscn -- %*
if errorlevel 1 pause
