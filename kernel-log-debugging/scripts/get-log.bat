@echo off
rem get-log.bat - collect the logs of a kernel test. For a tester on Windows.
rem Put this file next to adb.exe. It only reads from the phone.
rem VERSION is written to the logs: testers keep old copies of this file.
setlocal
set "VERSION=1"
cd /d "%~dp0"
where adb >nul 2>nul || (echo adb was not found. Put this file in your platform-tools folder. & pause & exit /b 1)
set "D=kernel-log-%RANDOM%%RANDOM%"
mkdir "%D%" || exit /b 1
echo Waiting for the phone. Connect USB. If the phone asks, allow USB debugging.
:wait
set "S="
for /f "delims=" %%s in ('adb get-state 2^>nul') do set "S=%%s"
if not defined S (timeout /t 2 /nobreak >nul & goto wait)
echo %S% get-log version %VERSION%> "%D%\state.txt"
adb shell uname -a > "%D%\kernel.txt" 2>&1
adb shell "getprop | grep -v -i serial" > "%D%\getprop.txt" 2>&1
if /i "%S%"=="recovery" goto recovery
adb logcat -d -b all -v threadtime > "%D%\logcat.txt" 2>&1
adb shell ps -A > "%D%\ps.txt" 2>&1
adb shell "su -c dmesg" > "%D%\dmesg-root.txt" 2>&1
adb shell "cat /proc/mounts /proc/filesystems" > "%D%\storage.txt" 2>&1
echo Making a full bug report. This takes 2 to 5 minutes. Do NOT unplug.
adb bugreport "%D%\bugreport.zip"
goto check
:recovery
adb shell dmesg > "%D%\dmesg.txt" 2>&1
adb pull /sys/fs/pstore "%D%"
adb pull /data/tombstones "%D%"
adb pull /data/system/dropbox "%D%"
adb pull /data/anr "%D%"
:check
adb get-state >nul 2>nul && (echo complete> "%D%\complete.txt") || (echo. & echo The phone was disconnected. Please run this file again.)
echo.
echo Done. Please zip this folder and send it in a PRIVATE chat: %CD%\%D%
pause
