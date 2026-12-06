@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Sync-Mods.ps1" %*
set "setupResult=%ERRORLEVEL%"
pause
exit /b %setupResult%
