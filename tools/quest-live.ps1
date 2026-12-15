# Live session on the Quest over USB: backend + VR app on this laptop, headset reaches both
# through adb reverse, so the page is http://localhost (a secure context, WebXR allowed) and
# talks to ws://localhost:8000/ws. A public HTTPS page (the Vercel build) cannot reach
# localhost: the browser blocks it, so live mode runs from here.
#
#   powershell -ExecutionPolicy Bypass -File tools\quest-live.ps1
#   powershell -ExecutionPolicy Bypass -File tools\quest-live.ps1 -Backend D:\path\to\Quantum-Learnathon-\backend
#
# Needs: Beni's repo set up once (README "Run it"), the Meta VR CLI (metavr), the headset in
# developer mode on a USB data cable with "Allow USB debugging" accepted.
param(
  [string]$Backend = (Join-Path $PSScriptRoot '..\..\Quantum-Learnathon-\backend'),
  [switch]$NoServers
)
$ErrorActionPreference = 'Stop'
$vr = Resolve-Path (Join-Path $PSScriptRoot '..')
$metavr = (Get-Command metavr -ErrorAction SilentlyContinue).Source
if (-not $metavr) { $metavr = Join-Path $env:USERPROFILE '.metavr\bin\metavr.exe' }
if (-not (Test-Path $metavr)) { throw 'metavr (Meta VR CLI) not found; adb from Android platform-tools works too: adb reverse tcp:5173 tcp:5173; adb reverse tcp:8000 tcp:8000' }

function Test-Port([int]$port) {
  try { (New-Object Net.Sockets.TcpClient('127.0.0.1', $port)).Close(); $true } catch { $false }
}

if (-not $NoServers) {
  if (Test-Port 8000) { Write-Host 'backend: already running on :8000' }
  else {
    $py = Join-Path $Backend '.venv\Scripts\python.exe'
    if (-not (Test-Path $py)) { throw "backend venv not found at $py; set it up first (backend README)" }
    Write-Host "backend: starting in a new window ($Backend)"
    Start-Process powershell -WorkingDirectory $Backend -ArgumentList '-NoExit', '-Command', "`$env:QFORGE_FRESH='1'; & '$py' -m uvicorn qforge.server:app --host 127.0.0.1 --port 8000"
  }
  if (Test-Port 5173) { Write-Host 'vr app: already running on :5173' }
  else {
    Write-Host 'vr app: starting the dev server in a new window'
    Start-Process powershell -WorkingDirectory $vr -ArgumentList '-NoExit', '-Command', 'npx vite --port 5173 --strictPort'
  }
  foreach ($p in 8000, 5173) {
    $t = 0; while (-not (Test-Port $p) -and $t -lt 60) { Start-Sleep 1; $t++ }
    if (-not (Test-Port $p)) { throw "nothing answered on :$p after 60 s; read its window" }
  }
  Write-Host 'backend health:' (Invoke-RestMethod http://127.0.0.1:8000/health | ConvertTo-Json -Compress)
}

$devices = & $metavr adb devices 2>&1 | Out-String
Write-Host $devices.Trim()
if ($devices -notmatch '\bdevice\b(?!s)') {
  Write-Host 'No headset over USB. Plug it in, put it on and accept "Allow USB debugging", then run this again.'
  exit 1
}
& $metavr adb reverse tcp:5173 tcp:5173
& $metavr adb reverse tcp:8000 tcp:8000
$url = 'http://localhost:5173/?source=live'
& $metavr device browser $url
Write-Host "Opened $url on the headset. If the cable drops, run this again (it re-adds the forwarding)."
