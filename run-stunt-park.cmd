@echo off
setlocal
if /I "%~1"=="crossing" (
    call "%~dp0run-endless-flight.cmd" --no-title --world=three_regions --seed=1 --bush-plane --at=-537,7800 --heading=0 --alt=48 %2 %3 %4 %5 %6 %7 %8 %9
    exit /b
)
set "start="
if /I "%~1"=="basin" set "start=--at=3210,3095 --alt=16 --heading=270"
if /I "%~1"=="arch" set "start=--at=2130,5820 --alt=17 --heading=0"
if /I "%~1"=="ravine" set "start=--at=1100,3030 --alt=22 --heading=113"
if /I "%~1"=="keep" set "start=--at=1990,6960 --alt=49 --heading=90"
if /I "%~1"=="dive" set "start=--at=1460,1502 --alt=205 --heading=0"
if /I "%~1"=="skylight" set "start=--at=1440,1780 --alt=16 --heading=0"
if /I "%~1"=="crown" set "start=--at=1920,1230 --alt=24 --heading=270"
if /I "%~1"=="drums" set "start=--at=938,1528 --alt=19 --heading=3.01"
if /I "%~1"=="meadow" set "start=--start-parked --at=2070,6220 --heading=238"
if /I "%~1"=="strand" set "start=--at=3550,4560 --alt=14 --heading=0"
if /I "%~1"=="split" set "start=--at=1446,4140 --alt=7 --heading=2.4"
if /I "%~1"=="fold" set "start=--at=2570,2780 --alt=55 --heading=350"
set "park=--no-title --world=stunt_park --seed=1 --hour=9.28 --day=0 --sun-bearing=96 --mood=alpine_morning --weather=off --cloud-cover=0.66 --cloud-clock=49 --cloud-lighting --preset=full --key=1.04 --fill=1.04 --haze-end=0.82"
if defined start (
    call "%~dp0run-endless-flight.cmd" %park% %start% %2 %3 %4 %5 %6 %7 %8 %9
) else (
    call "%~dp0run-endless-flight.cmd" %park% %*
)
