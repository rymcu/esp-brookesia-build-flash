@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0package-merged-firmware.ps1" %*
set "EXITCODE=%ERRORLEVEL%"
endlocal & exit /b %EXITCODE%
