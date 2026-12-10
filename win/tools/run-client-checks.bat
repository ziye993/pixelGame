@echo off
rem Runs every client headless check with a timeout. See run-client-checks.ps1.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-client-checks.ps1"
