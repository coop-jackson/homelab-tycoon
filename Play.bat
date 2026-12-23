@echo off
rem Starts the game with the Godot copy next to this project.
cd /d "%~dp0"
set "GODOT=%~dp0..\Godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot was not found at "%GODOT%".
  pause
  exit /b 1
)
rem Pictures, fonts and sounds are prepared once for every new version.
set "VER=unknown"
for /f "tokens=2 delims==" %%v in ('findstr /b "config/version" project.godot') do set "VER=%%~v"
if not exist ".godot\ready-%VER%.txt" (
  echo Preparing version %VER%. This takes a moment.
  "%GODOT%" --headless --path . --import
  echo done> ".godot\ready-%VER%.txt"
)
start "" "%GODOT%" --path .
