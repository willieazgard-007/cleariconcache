@echo off
rem Commits every change in the project and pushes it to GitHub.
rem   _CommitPush.bat     shows the changes and asks "Commit and push? (Y/N)";
rem                       Y = git add -A, git commit and git push
rem The commit message is made automatically: date and time plus the changed files.
rem With no changes it only pushes commits that are not on GitHub yet.
rem Any answer other than Y cancels. At the end a countdown closes the window;
rem press any key to keep it open.
rem First deletes the Delphi IDE's per-user and backup files (*.identcache *.local
rem *.dsk *.vlb *.~*) in the project folder and its sub folders (not in
rem __history / __recovery, the IDE's own backups), so they never show up.
setlocal EnableDelayedExpansion
cd /d "%~dp0"
set "MSGFILE=%TEMP%\ClearIconCache_CommitMessage.txt"

where git >nul 2>nul || (echo Git is not installed or not on the PATH. & goto :error)

rem tidy up the IDE's per-user files first, so they never show up as changes
echo Cleaning project...
call :clean "%CD%"
for /d %%D in (*) do if /i not "%%D"=="__history" if /i not "%%D"=="__recovery" if /i not "%%D"==".git" call :clean "%CD%\%%D"
echo.

echo Branch:
git branch --show-current
echo.

set "CHANGES="
for /f "delims=" %%L in ('git status --porcelain') do set "CHANGES=1"
if not defined CHANGES goto :nochanges

echo Changes:
git status --short
echo.
set "ANSWER="
set /p "ANSWER=Commit and push? (Y/N): "
if /i not "!ANSWER!"=="Y" (
  echo Cancelled: nothing committed.
  set "EXIT_CODE=0"
  goto :finish
)
rem automatic message: date and time, then the changed files
for /f "delims=" %%D in ('powershell -NoProfile -Command "Get-Date -Format 'yyyy-MM-dd HH:mm'"') do set "STAMP=%%D"
> "%MSGFILE%" echo Changes !STAMP!
>> "%MSGFILE%" echo.
git status --short >> "%MSGFILE%"
git add -A || goto :error
git commit -q -F "%MSGFILE%" || goto :error
del /q "%MSGFILE%" 2>nul
echo.
echo Committed:
git log -1 --oneline
goto :push

:nochanges
echo No changes to commit.
set "AHEAD=0"
for /f %%N in ('git rev-list --count @{u}..HEAD 2^>nul') do set "AHEAD=%%N"
if "%AHEAD%"=="0" (
  echo Everything is already on GitHub.
  set "EXIT_CODE=0"
  goto :finish
)
echo %AHEAD% commit^(s^) not pushed yet.

:push
echo.
echo Pushing to GitHub...
git push && goto :pushed
echo.
echo The push was refused: GitHub has commits this PC does not have.
echo Getting them first ^(git pull --rebase^)...
git pull --rebase || (echo Could not merge them automatically: fix it by hand, then run this again. & goto :error)
git push || goto :error

:pushed
echo.
echo DONE: committed and pushed.
set "EXIT_CODE=0"
goto :finish

:error
echo.
echo COMMIT / PUSH FAILED
set "EXIT_CODE=1"

:finish
call :countdown 5
exit /b %EXIT_CODE%

rem ---------------------------------------------------------------------------
rem delete the IDE's per-user and backup files in folder %1 (not its sub folders)
rem ---------------------------------------------------------------------------
:clean
for %%E in (vlb identcache local dsk) do del /q "%~1\*.%%E" 2>nul
del /q "%~1\*.~*" 2>nul
goto :eof

rem ---------------------------------------------------------------------------
rem countdown in seconds; a key press stops it and keeps the window open
rem ---------------------------------------------------------------------------
:countdown
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=%~1; try { while ($s -gt 0) { Write-Host -NoNewline ('Closing in ' + $s + ' s - press any key to keep this window open...   ' + [char]13); $end = (Get-Date).AddSeconds(1); while ((Get-Date) -lt $end) { if ([Console]::KeyAvailable) { [void][Console]::ReadKey($true); Write-Host ''; exit 1 }; Start-Sleep -Milliseconds 50 }; $s-- }; Write-Host '' } catch { }; exit 0"
if errorlevel 1 (
  echo.
  echo Press any key to close . . .
  pause >nul
)
goto :eof
