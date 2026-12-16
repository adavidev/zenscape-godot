@echo off
rem North to Nahanni. Pass --heading=180 to face Amberlands instead.
call "%~dp0run-endless-flight.cmd" --no-title --world=three_regions --seed=1 %*
