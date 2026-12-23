@echo off
rem Starts the game with the Godot copy next to this project.
cd /d "%~dp0"
set "GODOT=%~dp0..\Godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot was not found at "%GODOT%".
  pause
  exit /b 1
)
if not exist ".godot\imported" (
  echo First start: preparing files. This takes a moment.
  "%GODOT%" --headless --path . --import
)
start "" "%GODOT%" --path .
