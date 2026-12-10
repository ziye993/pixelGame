@echo off
rem Installs Rust (if missing) with the self-contained GNU toolchain, then
rem builds the PixDog server binaries into win\server\target\release.
rem Progress: win\run\build-server.log   Result: win\run\build-server-result.txt
setlocal
set "LOG=%~dp0..\run\build-server.log"
set "RESULT=%~dp0..\run\build-server-result.txt"
set "CARGO_HOME=%USERPROFILE%\.cargo"
set "RUSTUP=%USERPROFILE%\.cargo\bin\rustup.exe"
set "CARGO=%USERPROFILE%\.cargo\bin\cargo.exe"
if not exist "%~dp0..\run" mkdir "%~dp0..\run"
echo running > "%RESULT%"
echo === build-server %DATE% %TIME% === > "%LOG%"

if not exist "%RUSTUP%" (
  echo Installing rustup with winget... >> "%LOG%"
  winget install --id Rustlang.Rustup -e --silent --accept-package-agreements --accept-source-agreements >> "%LOG%" 2>&1
)
if not exist "%RUSTUP%" (
  echo rustup was not found after install >> "%LOG%"
  echo FAILED rustup-missing > "%RESULT%"
  exit /b 1
)

echo Installing the GNU toolchain (bundles its own linker)... >> "%LOG%"
"%RUSTUP%" toolchain install stable-x86_64-pc-windows-gnu --profile minimal >> "%LOG%" 2>&1
if errorlevel 1 (
  echo FAILED toolchain > "%RESULT%"
  exit /b 1
)

echo Building the server... >> "%LOG%"
"%CARGO%" +stable-x86_64-pc-windows-gnu build --release --manifest-path "%~dp0..\server\Cargo.toml" >> "%LOG%" 2>&1
if errorlevel 1 (
  echo FAILED build > "%RESULT%"
  exit /b 1
)
echo OK > "%RESULT%"
