@echo off
rem Runs the Godot client straight from win/client source with the same fixed
rem development connection that PixelGameDevTools uses, so UI work can be
rem checked without exporting a build. Start the server from DevTools first.
setlocal
set "GODOT=%~dp0godot\editor\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot not found at "%GODOT%"
  pause
  exit /b 1
)
set PIXELGAME_CANONICAL_DEV_LAUNCH=1
set PIXELGAME_DEV_ADDR=127.0.0.1
set PIXELGAME_DEV_PORT=17660
set PIXELGAME_DEV_KEY=slice-alpha
set PIXELGAME_WORLD=map_20260731_121503
start "" "%GODOT%" --path "%~dp0..\client" --windowed --resolution 1920x1080
