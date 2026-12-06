@echo off
setlocal DisableDelayedExpansion
call "%~dp0Setup-Windows.cmd" -MakeImport %*
exit /b %ERRORLEVEL%
