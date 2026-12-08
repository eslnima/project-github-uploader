@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%.github-uploader\Upload-To-GitHub.ps1"

where powershell.exe >nul 2>&1
if errorlevel 1 (
  echo Windows PowerShell was not found.
  pause
  exit /b 1
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" -ProjectPath "%SCRIPT_DIR%." %*
if errorlevel 1 (
  echo.
  echo The uploader finished with an error.
)
echo.
pause
