# Imports the Godot client project and runs every headless check in
# client/tests with a per-check timeout. Writes run/client-checks.log and a
# one-line-per-check summary in run/client-checks-summary.txt.
$ErrorActionPreference = 'Continue'
# Stop Godot processes left behind by an earlier stuck run of this script.
Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -like "$PSScriptRoot\godot\editor\*" } | Stop-Process -Force -ErrorAction SilentlyContinue
# Also stop an older copy of the batch runner that may still be looping.
$parentId = (Get-CimInstance Win32_Process -Filter "ProcessId=$PID").ParentProcessId
Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | Where-Object { $_.CommandLine -like '*run-client-checks.bat*' -and $_.ProcessId -ne $parentId } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*run-client-checks.ps1*' -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 500
Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -like "$PSScriptRoot\godot\editor\*" } | Stop-Process -Force -ErrorAction SilentlyContinue
$root = Split-Path -Parent $PSScriptRoot
$godot = Join-Path $PSScriptRoot 'godot\editor\Godot_v4.7.2-stable_win64_console.exe'
$client = Join-Path $root 'client'
$runDir = Join-Path $root 'run'
New-Item -ItemType Directory -Force -Path $runDir | Out-Null
$log = Join-Path $runDir 'client-checks.log'
$summary = Join-Path $runDir 'client-checks-summary.txt'
$out = Join-Path $runDir 'client-check-out.tmp'
$err = Join-Path $runDir 'client-check-err.tmp'
Set-Content -Path $log -Value "" -Encoding UTF8
Set-Content -Path $summary -Value "" -Encoding UTF8


function Invoke-Godot([string[]]$arguments, [int]$seconds) {
  $p = Start-Process -FilePath $godot -ArgumentList $arguments -RedirectStandardOutput $out -RedirectStandardError $err -NoNewWindow -PassThru
  $null = $p.Handle  # keeps ExitCode readable after WaitForExit(timeout)
  $status = ''
  if (-not $p.WaitForExit($seconds * 1000)) {
    Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
    $p.WaitForExit()
    $status = 'TIMEOUT'
  } else {
    $status = "exit=$($p.ExitCode)"
  }
  Add-Content -Path $log -Value (Get-Content -Raw -ErrorAction SilentlyContinue $out) -Encoding UTF8
  Add-Content -Path $log -Value (Get-Content -Raw -ErrorAction SilentlyContinue $err) -Encoding UTF8
  return $status
}

Add-Content -Path $log -Value "=== import ===" -Encoding UTF8
$s = Invoke-Godot @('--headless', '--path', "`"$client`"", '--import') 900
Add-Content -Path $summary -Value "import $s" -Encoding UTF8

$only = $env:PIXELGAME_CHECKS
$tests = Get-ChildItem -Path (Join-Path $client 'tests') -Filter 'check_*.gd' | Sort-Object Name
foreach ($t in $tests) {
  $name = [IO.Path]::GetFileNameWithoutExtension($t.Name)
  if ($only -and -not ($only.Split(',') -contains $name)) { continue }
  Add-Content -Path $log -Value "`n=== $name ===" -Encoding UTF8
  $env:PIXELGAME_CHECK = "res://tests/$($t.Name)"
  $s = Invoke-Godot @('--headless', '--path', "`"$client`"", '--script', 'res://tests/run_check.gd') 120
  Add-Content -Path $log -Value $s -Encoding UTF8
  Add-Content -Path $summary -Value "$name $s" -Encoding UTF8
}
Remove-Item -ErrorAction SilentlyContinue $out, $err
Add-Content -Path $summary -Value "done" -Encoding UTF8
