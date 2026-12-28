@echo off
setlocal
for %%I in ("%~dp0..") do set "ROOT=%%~fI"
cd /d "%ROOT%\searxng"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%ROOT%\scripts\run.ps1" -Root "%ROOT%" -BrokerMode Disabled >> "%ROOT%\searxng-run.log" 2>> "%ROOT%\searxng-run.err.log"
endlocal
