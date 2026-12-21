<#
.SYNOPSIS
  Bindet den Wemos D1 Mini (USB-Serial CH340) an WSL und haengt ihn ein.

.DESCRIPTION
  - "usbipd bind"   ist PERSISTENT: bleibt ueber Reboots erhalten, bis man
                    "usbipd unbind --busid X" ausfuehrt.
  - "usbipd attach" ist NICHT persistent: nach Windows-Reboot, nach Abziehen
                    und nach "wsl --shutdown" muss neu attached werden.
  - "--auto-attach" haengt das Geraet automatisch wieder ein, wenn es im
                    laufenden Windows-Betrieb abgezogen und neu gesteckt wird.

  Das Skript fordert bei Bedarf selbst Administratorrechte an (UAC-Dialog).

.EXAMPLE
  Doppelklick auf attach-usb.cmd
  oder in PowerShell:  .\attach-usb.ps1
#>

$ErrorActionPreference = 'Stop'
$usbipd = 'C:\Program Files\usbipd-win\usbipd.exe'
$vidpid = '1a86:7523'   # CH340 = Wemos D1 Mini

# --- Selbst-Elevation -------------------------------------------------
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'Administratorrechte erforderlich - UAC-Dialog bestaetigen ...' -ForegroundColor Yellow
    Start-Process powershell -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', "`"$PSCommandPath`""
    )
    exit
}

if (-not (Test-Path $usbipd)) {
    Write-Host "usbipd-win nicht gefunden: $usbipd" -ForegroundColor Red
    exit 1
}

# --- BUSID automatisch ermitteln --------------------------------------
$lines = & $usbipd list
$deviceLine = ($lines -split "`r?`n") | Where-Object { $_ -match [regex]::Escape($vidpid) } | Select-Object -First 1

if (-not $deviceLine) {
    Write-Host "Kein Geraet mit VID:PID $vidpid gefunden." -ForegroundColor Red
    Write-Host 'Ist der Wemos D1 Mini eingesteckt? Kabel ok (Datenkabel, kein reines Ladekabel)?'
    & $usbipd list
    exit 1
}

$busid = ($deviceLine -split '\s+')[0]
Write-Host "Geraet: $deviceLine"
Write-Host "BUSID : $busid"
Write-Host ''

# --- bind (persistent) + attach ---------------------------------------
Write-Host '>>> usbipd bind   (dauerhaft)' -ForegroundColor Cyan
& $usbipd bind --busid $busid
if ($LASTEXITCODE -ne 0) {
    Write-Host 'bind fehlgeschlagen (evtl. bereits gebunden - dann ist das ok).' -ForegroundColor Yellow
}

Write-Host '>>> usbipd attach (mit --auto-attach)' -ForegroundColor Cyan
& $usbipd attach --wsl --busid $busid --auto-attach
if ($LASTEXITCODE -ne 0) {
    Write-Host 'attach fehlgeschlagen.' -ForegroundColor Red
}

Write-Host ''
Write-Host '--- aktueller Zustand ---' -ForegroundColor Cyan
& $usbipd list

Write-Host ''
Write-Host 'In WSL pruefen:  ls -l /dev/ttyUSB0' -ForegroundColor Green
Write-Host 'Danach in WSL:   ~/.platformio/penv/bin/pio device list' -ForegroundColor Green
