@echo off
rem Builds ClearIconCache.exe (Release, Win32) into this folder without the IDE
cd /d "%~dp0"
call "C:\Program Files (x86)\Embarcadero\RAD Studio\10.0\bin\rsvars.bat"
msbuild ClearIconCache.dproj /t:Build /p:Config=Release /p:Platform=Win32 /v:minimal
pause
