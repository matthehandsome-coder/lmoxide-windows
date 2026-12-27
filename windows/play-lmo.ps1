# Play LMO: starts the LMOxide server hidden, points the game at it, opens the launcher, and stops the
# server again once the game is closed. Run it through "Play LMO.bat".
$ErrorActionPreference = 'Stop'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Host.UI.RawUI.WindowTitle = 'Play LMO'

# --- where the game is: the "LEGO Minifigures Online" folder next to this one, or game-folder.txt
# (looks in the folders above too, so it works however the zip was extracted)
$Game = $null
$up = $Here
foreach ($i in 1..3) {
    $up = Split-Path -Parent $up
    if (-not $up) { break }
    $try = Join-Path $up 'LEGO Minifigures Online'
    if (Test-Path (Join-Path $try 'LMO.exe')) { $Game = $try; break }
}
if (-not $Game) { $Game = Join-Path (Split-Path -Parent $Here) 'LEGO Minifigures Online' }
$override = Join-Path $Here 'game-folder.txt'
if (Test-Path $override) { $Game = (Get-Content $override -Raw).Trim() }
if (-not (Test-Path (Join-Path $Game 'LMO.exe'))) {
    Write-Host "Can't find the game (LMO.exe) in: $Game"
    Write-Host "Put the game folder's full path in game-folder.txt next to this script."
    Read-Host 'Press Enter to close'; exit 1
}
$Data = Join-Path $Here 'data'
New-Item -ItemType Directory -Force -Path $Data | Out-Null
$Http = 'http://127.0.0.1:8080'

# --- the server's settings (TOML literal strings: backslashes in Windows paths are fine)
$cfg = Join-Path $Here 'lmoxide.toml'
$toml = @"
# written by play-lmo.ps1 on every start
data_dir = '$Data'
public_host = "127.0.0.1"

[http]
bind = "127.0.0.1:8080"

[game]
bind = "127.0.0.1"
# Progression = level up from 1 as on live; Maxed = everything unlocked
modes = "progression:7100,maxed:7103"
content-dir = '$(Join-Path $Here 'content')'
# accounts are made the first time you log in; GM level 2 gives the test commands
auto-register = true
default-gm-level = 2

[api]
registration = "open"

[patch]
server-name = "Matt's LMO"
client-dir = '$Game'
public-http-port = 8080
"@
# no byte-order mark (Windows PowerShell adds one with Set-Content, and the server's TOML reader rejects it)
[IO.File]::WriteAllText($cfg, $toml, (New-Object Text.UTF8Encoding $false))

function Get-Info {
    try { return Invoke-RestMethod -Uri "$Http/lmoxide/v1/info" -TimeoutSec 3 } catch { return $null }
}

# --- start the server (unless it's already running)
$server = $null
$info = Get-Info
if ($info) {
    Write-Host 'The LMOxide server is already running.'
} else {
    Write-Host 'Starting the LMOxide server in the background...'
    $sp = @{ FilePath = (Join-Path $Here 'lmoxide.exe'); ArgumentList = @('--config', "`"$cfg`""); WorkingDirectory = $Here; PassThru = $true
             RedirectStandardOutput = (Join-Path $Here 'server.log'); RedirectStandardError = (Join-Path $Here 'server-errors.log') }
    if ($env:OS -eq 'Windows_NT') { $sp.WindowStyle = 'Hidden' }
    $server = Start-Process @sp
    $t0 = Get-Date
    while (-not ($info = Get-Info) -or -not ($info.ready -contains 'windows')) {
        if ($server.HasExited) {
            Write-Host ''
            Write-Host 'The server stopped while starting. The end of its log:'
            Get-Content (Join-Path $Here 'server.log'), (Join-Path $Here 'server-errors.log') -Tail 25 -ErrorAction SilentlyContinue
            Read-Host 'Press Enter to close'; exit 1
        }
        $secs = [int]((Get-Date) - $t0).TotalSeconds
        Write-Host ("`r  waiting for it to be ready ({0}s - the very first start reads every game file once, which takes a few minutes)" -f $secs) -NoNewline
        Start-Sleep -Seconds 2
    }
    Write-Host ''
    Write-Host 'Server ready.'
}

# --- point the game at the server: its LMO.exe (patched with this server's login key) and LocalConfig.xml
function Backup-Once([string]$file, [string]$backup) { if (-not (Test-Path $backup)) { Copy-Item $file $backup } }
$m = (Invoke-RestMethod -Uri "$Http/lmoxide/v1/manifest/windows" -TimeoutSec 10).manifest | ConvertFrom-Json
$exeEntry = $m.files | Where-Object { $_.path -eq 'LMO.exe' }
$exe = Join-Path $Game 'LMO.exe'
if ($exeEntry -and (Get-FileHash $exe -Algorithm SHA256).Hash.ToLower() -ne $exeEntry.sha256) {
    $blob = Join-Path $Data ('patch-data\blobs\' + $exeEntry.sha256)
    if (Test-Path $blob) {
        Backup-Once $exe (Join-Path $Game 'LMO.funcom.exe')
        Copy-Item $blob $exe -Force
        Write-Host "Patched LMO.exe with this server's login key (original kept as LMO.funcom.exe)."
    }
}
$lc = Join-Path $Game 'LocalConfig.xml'
$want = (Invoke-WebRequest -Uri "$Http/control/lmo_live/LocalConfig.xml" -UseBasicParsing -TimeoutSec 10).Content
if (-not (Test-Path $lc) -or ((Get-Content $lc -Raw) -ne $want)) {
    if (Test-Path $lc) { Backup-Once $lc (Join-Path $Game 'LocalConfig.before-lmoxide.xml') }
    [IO.File]::WriteAllText($lc, $want)
    Write-Host 'Pointed LocalConfig.xml at the server (original kept as LocalConfig.before-lmoxide.xml).'
}

# --- play
Write-Host 'Opening the game launcher. Log in with any name and a password of 8+ characters - the account is made the first time.'
Start-Process -FilePath (Join-Path $Game 'Launcher.exe') -WorkingDirectory $Game | Out-Null
if (-not $server) { Write-Host 'The server was already running, so this window leaves it running.'; Start-Sleep 5; exit }

Write-Host 'Leave this window open (you can minimise it). The server stops by itself when the game closes.'
$names = 'Launcher', 'LMO', 'LegoDX9', 'Lego'
Start-Sleep -Seconds 20
while ($true) {
    $running = Get-Process -Name $names -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($Game, [StringComparison]::OrdinalIgnoreCase) }
    if (-not $running) { break }
    Start-Sleep -Seconds 3
}
Write-Host 'Game closed - saving and stopping the server...'
Start-Sleep -Seconds 8      # characters are saved when you disconnect; give it a moment
if (-not $server.HasExited) { Stop-Process -Id $server.Id -Force }
Write-Host 'Done.'
Start-Sleep -Seconds 2
