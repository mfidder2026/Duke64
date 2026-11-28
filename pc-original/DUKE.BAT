@echo off
REM DOS Games Archive DOSBox launch script
REM 
REM Game: Duke Nukem Shareware
REM Configuration: standard
REM 
aspect true
cls
if exist DUKE\DN1.EXE goto run
echo Setting up game files, please wait...
cycles max
core simple
unzip -qq duke1.zip -d DUKE\
core auto
:run
cycles auto 3300
cd DUKE
cls
DN1.EXE
PAUSE >NUL
cd..
cycles auto 6075 98%% limit 33445
cls
echo Thank you for playing Duke Nukem!
echo.
echo To play again, type DUKE and press Enter
echo.
echo Your DOS Games Archive http://www.dosgamesarchive.com/
@echo on