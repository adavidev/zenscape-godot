@echo off
cd /d "%~dp0"
python tools\play.py studies/island_town_gallery.tscn -- %*
if errorlevel 1 pause
