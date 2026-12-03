# Installs the "Extract Audio" right-click menu for the current user (no admin rights needed).
#   Install.cmd runs this from the download folder: it copies the files and builds the launcher.
#   The setup program (installer\ExtractAudio.nsi) runs it with -FromInstaller after it has put
#   the files in place: then it only registers the menu, and never stops to ask anything.
param([switch]$FromInstaller)
$ErrorActionPreference = 'Stop'

# Video types that get the menu entry. Add or remove extensions here if you like, then run
# Install.cmd again: the menu is removed from every type first, so dropped types are cleaned up.
$Extensions = @('.mp4', '.mkv', '.mov', '.avi', '.wmv', '.flv', '.webm', '.m4v',
    '.mts', '.m2ts', '.mxf', '.ts', '.3gp', '.mpg', '.mpeg', '.vob')

$InstallDir = if ($FromInstaller) { $PSScriptRoot } else { Join-Path $env:LOCALAPPDATA 'ExtractAudioMenu' }
$inPlace = [System.IO.Path]::GetFullPath($PSScriptRoot).TrimEnd([char]92) -ieq [System.IO.Path]::GetFullPath($InstallDir).TrimEnd([char]92)

. (Join-Path $PSScriptRoot 'MenuRegistry.ps1')

# Looks for an FFmpeg already on this PC (used only when the bundled one is missing)
function Find-FFmpeg {
    $candidates = @((Join-Path $InstallDir 'ffmpeg.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\ffmpeg.exe'))
    $cmd = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $candidates += $cmd.Source }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return $c }
    }
    return $null
}

$version = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'VERSION') -TotalCount 1).Trim()
Write-Host ''
Write-Host "== Extract Audio $version`: installing ==" -ForegroundColor Cyan

# 1. Copy files (the setup program has already put them in place)
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
if (-not $inPlace) {
    foreach ($f in 'ExtractAudio.ps1', 'ExtractAudioDialog.cs', 'ExtractAudioLauncher.cs', 'VERSION', 'icon.png') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $f) -Destination $InstallDir -Force
        Unblock-File -LiteralPath (Join-Path $InstallDir $f) -ErrorAction SilentlyContinue
    }
}
$scriptPath = Join-Path $InstallDir 'ExtractAudio.ps1'

# 2. FFmpeg (the tool that does the actual extraction): a small copy ships in the ffmpeg folder
$bundled = Join-Path $PSScriptRoot 'ffmpeg'
$ffmpegDir = Join-Path $InstallDir 'ffmpeg'
if ($inPlace -and (Test-Path -LiteralPath (Join-Path $ffmpegDir 'ffmpeg.exe'))) {
    Write-Host 'FFmpeg included.' -ForegroundColor Green
}
elseif (Test-Path -LiteralPath (Join-Path $bundled 'ffmpeg.exe')) {
    New-Item -ItemType Directory -Force -Path $ffmpegDir | Out-Null
    Get-ChildItem -LiteralPath $bundled -File | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $ffmpegDir -Force
        Unblock-File -LiteralPath (Join-Path $ffmpegDir $_.Name) -ErrorAction SilentlyContinue
    }
    Write-Host 'FFmpeg included.' -ForegroundColor Green
}
elseif (Find-FFmpeg) {
    Write-Host 'Using the FFmpeg already on this PC.' -ForegroundColor Green
}
else {
    Write-Host ''
    Write-Host 'FFmpeg (the tool that does the actual extraction) is missing from this folder and was not found on this PC.' -ForegroundColor Yellow
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($winget -and -not $FromInstaller) {
        $answer = Read-Host 'Install it now with winget (Gyan.FFmpeg)? [Y/N]'
        if ($answer -match '^[Yy]') {
            & winget install --id Gyan.FFmpeg -e --accept-source-agreements --accept-package-agreements
        }
    }
    if (-not (Find-FFmpeg)) {
        Write-Host ''
        Write-Host 'FFmpeg is still missing. The menu will be installed, but extraction will not work until you either:' -ForegroundColor Yellow
        Write-Host '  - run:  winget install Gyan.FFmpeg'
        Write-Host "  - or copy ffmpeg.exe into: $InstallDir"
    }
}

# 3. The windowless launcher: the setup program brings a ready-made one; otherwise it is built here
#    with the C# compiler that ships with Windows
$launcherExe = Join-Path $InstallDir 'ExtractAudioLauncher.exe'
$useLauncher = $false
if ($FromInstaller -and (Test-Path -LiteralPath $launcherExe)) {
    $useLauncher = $true
}
$csc = @("$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
    "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe") |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if ($csc -and -not $useLauncher) {
    if (Test-Path -LiteralPath $launcherExe) { Remove-Item -LiteralPath $launcherExe -Force -ErrorAction SilentlyContinue }
    & $csc /nologo /target:winexe "/out:$launcherExe" (Join-Path $InstallDir 'ExtractAudioLauncher.cs') | Out-Null
    $useLauncher = ($LASTEXITCODE -eq 0) -and (Test-Path -LiteralPath $launcherExe)
}
if (-not $useLauncher) {
    Write-Host 'Could not build the silent launcher; using PowerShell directly (a window may flash briefly).' -ForegroundColor Yellow
}

function Get-MenuCommand([string]$Mode) {
    if ($useLauncher) {
        return ('"{0}" {1} "%1"' -f $launcherExe, $Mode)
    }
    return ('powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Mode {1} -Path "%1"' -f $scriptPath, $Mode)
}

# 4. Register the menu (per-user, HKCU). Old entries go first, from every file type.
$items = @(
    @{ Key = '1_Original'; Label = 'Original quality (no re-encode)'; Command = (Get-MenuCommand 'Original') },
    @{ Key = '2_Mp3'; Label = 'MP3 (320 kbps)'; Command = (Get-MenuCommand 'Mp3') },
    @{ Key = '3_Wav'; Label = 'WAV (24-bit, for editing)'; Command = (Get-MenuCommand 'Wav') }
)
[void](Remove-ExtractAudioRegistry)
Add-ExtractAudioMenu $Extensions $items
if ($useLauncher) {
    # Notifications named "Extract Audio"; clicking one shows the new file in its folder
    Add-ExtractAudioNotifications $launcherExe (Join-Path $InstallDir 'icon.png')
}

Write-Host ''
Write-Host 'Done. Right-click a video file and look for "Extract Audio".' -ForegroundColor Green
Write-Host 'On Windows 11, click "Show more options" (or press Shift+F10) first.'
Write-Host ''
