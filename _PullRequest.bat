@echo off
rem Gets files back from GitHub: undo changes made on this PC, file by file or all.
rem   _PullRequest.bat   gets the latest from GitHub, shows the files that differ
rem                      from it and asks for each file (Y/N/A/Q):
rem                      Y = get GitHub's version of this file back
rem                      N = keep this PC's version
rem                      A = this file and all the files after it
rem                      Q = stop (the files after it stay as they are)
rem   ... nowait         close at once (no countdown, for scripts)
rem Changed files get GitHub's version, files deleted here come back, and files
rem committed here but never pushed are removed. New files that were never
rem committed are only listed: they are not on GitHub, so they stay.
rem When every file was taken the branch also moves to GitHub's latest commit
rem (git merge --ff-only), so new work from another PC arrives too.
rem At the end a countdown closes the window; press any key to keep it open.
setlocal EnableDelayedExpansion
cd /d "%~dp0"
set "NOWAIT="
for %%A in (%*) do if /i "%%~A"=="nowait" set "NOWAIT=1"
set "LIST=%TEMP%\ClearIconCache_PullList.txt"
set "NEWLIST=%TEMP%\ClearIconCache_PullNew.txt"

where git >nul 2>nul || (echo Git is not installed or not on the PATH. & goto :error)

set "BRANCH="
for /f "delims=" %%B in ('git branch --show-current') do set "BRANCH=%%B"
if not defined BRANCH (echo Not on a branch. & goto :error)
set "REMOTE=origin/!BRANCH!"
echo Branch:
echo !BRANCH!
echo.

echo Getting the latest from GitHub...
git fetch -q origin || goto :error
git rev-parse -q --verify "!REMOTE!" >nul || (echo GitHub has no branch !BRANCH!. & goto :error)
echo.

rem the files that differ from GitHub: changed / deleted here (M, D) or only here (A)
git -c core.quotepath=off diff --no-renames --name-status "!REMOTE!" > "%LIST%" || goto :error
git -c core.quotepath=off ls-files --others --exclude-standard > "%NEWLIST%"
set "COUNT=0"
for /f "usebackq delims=" %%L in ("%LIST%") do set /a COUNT+=1
set "NEWCOUNT=0"
for /f "usebackq delims=" %%L in ("%NEWLIST%") do set /a NEWCOUNT+=1

if !COUNT!==0 (
  echo Every file is the same as on GitHub.
  call :shownew
  call :fastforward
  set "EXIT_CODE=0"
  goto :finish
)

echo Files that differ from GitHub:
echo   M = changed on this PC, D = deleted on this PC, A = only on this PC
echo.
type "%LIST%"
echo.
echo For each file: Y = get GitHub's version back, N = keep this PC's version,
echo                A = this file and all the others, Q = stop
echo.

set "ALL="
set "STOP="
set "TAKEN=0"
set "KEPT=0"
set "FAILED=0"
for /f "usebackq tokens=1* delims=	" %%S in ("%LIST%") do call :onefile "%%S" "%%T"

echo.
echo Got from GitHub: !TAKEN!   Kept: !KEPT!   Failed: !FAILED!
if defined STOP echo Stopped: the files after it were not asked.
call :shownew

rem everything taken: also move the branch to GitHub's latest commit
if !KEPT!==0 if !FAILED!==0 if not defined STOP call :fastforward

del /q "%LIST%" "%NEWLIST%" 2>nul
if not !FAILED!==0 goto :error
echo.
echo DONE.
set "EXIT_CODE=0"
goto :finish

rem ---------------------------------------------------------------------------
rem one file: %1 = status (M / D / A), %2 = path
rem ---------------------------------------------------------------------------
:onefile
if defined STOP goto :eof
set "ST=%~1"
set "FILE=%~2"
if "!ST!"=="A" (
  set "QUESTION=only on this PC - remove it?"
) else (
  if "!ST!"=="D" (set "QUESTION=deleted - get it back?") else (set "QUESTION=get GitHub's version?")
)
if defined ALL (
  rem show the file (A was answered before): the result follows on the same line
  <nul set /p "=[!ST!] !FILE!"
  goto :take
)
set "ANSWER="
set /p "ANSWER=[!ST!] !FILE! - !QUESTION! (Y/N/A/Q): "
if /i "!ANSWER!"=="A" (
  set "ALL=1"
  goto :take
)
if /i "!ANSWER!"=="Y" goto :take
if /i "!ANSWER!"=="Q" (
  set "STOP=1"
  goto :eof
)
set /a KEPT+=1
echo     kept this PC's version
goto :eof

:take
if "!ST!"=="A" (
  git rm -q -f -- "!FILE!" >nul
) else (
  git restore --source="!REMOTE!" --staged --worktree -- "!FILE!"
)
if errorlevel 1 (
  set /a FAILED+=1
  echo     FAILED: !FILE!
  goto :eof
)
set /a TAKEN+=1
if "!ST!"=="A" (echo     removed) else (echo     got GitHub's version)
goto :eof

rem ---------------------------------------------------------------------------
rem new files that were never committed (not on GitHub): listed, left alone
rem ---------------------------------------------------------------------------
:shownew
if !NEWCOUNT!==0 goto :eof
echo.
echo New files on this PC that were never committed (not on GitHub, left as they are):
type "%NEWLIST%"
goto :eof

rem ---------------------------------------------------------------------------
rem move the branch to GitHub's latest commit when that only adds commits
rem ---------------------------------------------------------------------------
:fastforward
set "AHEAD=0"
set "BEHIND=0"
for /f %%N in ('git rev-list --count "!REMOTE!..HEAD"') do set "AHEAD=%%N"
for /f %%N in ('git rev-list --count "HEAD..!REMOTE!"') do set "BEHIND=%%N"
if not "!AHEAD!"=="0" (
  echo.
  echo This PC has !AHEAD! commit^(s^) that are not on GitHub. The files now match GitHub;
  echo _CommitPush.bat records that as a new commit.
  goto :eof
)
if "!BEHIND!"=="0" goto :eof
echo.
echo Moving to GitHub's latest commit ^(!BEHIND! new^)...
git merge -q --ff-only "!REMOTE!" || (echo Could not move to GitHub's latest commit. & set /a FAILED+=1)
goto :eof

:error
echo.
echo PULL FAILED
set "EXIT_CODE=1"

:finish
del /q "%LIST%" "%NEWLIST%" 2>nul
if not defined NOWAIT call :countdown 5
exit /b %EXIT_CODE%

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
