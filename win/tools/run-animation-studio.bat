@echo off
rem Animation desk: flying dragon (preview only) and Leader 03. Slow-mo / scrub / orbit.
rem Does not need the game server. Close with Esc or the window X.
setlocal
set "GODOT=%~dp0godot\editor\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot not found at "%GODOT%"
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0..\client" --windowed --resolution 1600x900 "res://tests/animation_studio.tscn"
