# Installs the "Extract Audio" right-click menu for the current user (no admin rights needed).
$ErrorActionPreference = 'Stop'

# Video types that get the menu entry. Add or remove extensions here if you like.
$Extensions = @('.mp4', '.mkv', '.mov', '.avi', '.wmv', '.flv', '.webm', '.m4v',
    '.mts', '.m2ts', '.mxf', '.ts', '.3gp', '.mpg', '.mpeg', '.vob')

$InstallDir = Join-Path $env:LOCALAPPDATA 'ExtractAudioMenu'
$KeyName = 'ExtractAudio'
$MenuName = 'Extract Audio'

function Find-Tool([string]$Name) {
    $exe = "$Name.exe"
    $candidates = @(
        (Join-Path $InstallDir $exe),
        (Join-Path $PSScriptRoot $exe),
        (Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links\$exe"),
        "C:\ffmpeg\bin\$exe",
        "C:\Program Files\ffmpeg\bin\$exe",
        "C:\ProgramData\chocolatey\bin\$exe"
    )
    $cmd = Get-Command $exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $candidates += $cmd.Source }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return $c }
    }
    $pkgs = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path -LiteralPath $pkgs) {
        $f = Get-ChildItem -LiteralPath $pkgs -Recurse -Filter $exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($f) { return $f.FullName }
    }
    return $null
}

Write-Host ''
Write-Host '== Extract Audio: installing ==' -ForegroundColor Cyan

# 1. Copy files
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
foreach ($f in 'ExtractAudio.ps1', 'ExtractAudioLauncher.cs') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $f) -Destination $InstallDir -Force
    Unblock-File -LiteralPath (Join-Path $InstallDir $f) -ErrorAction SilentlyContinue
}
$scriptPath = Join-Path $InstallDir 'ExtractAudio.ps1'

# 2. Make sure FFmpeg is available
if (-not ((Find-Tool 'ffmpeg') -and (Find-Tool 'ffprobe'))) {
    Write-Host ''
    Write-Host 'FFmpeg (the tool that does the actual extraction) was not found on this PC.' -ForegroundColor Yellow
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($winget) {
        $answer = Read-Host 'Install it now with winget (Gyan.FFmpeg)? [Y/N]'
        if ($answer -match '^[Yy]') {
            & winget install --id Gyan.FFmpeg -e --accept-source-agreements --accept-package-agreements
        }
    }
    if (-not ((Find-Tool 'ffmpeg') -and (Find-Tool 'ffprobe'))) {
        Write-Host ''
        Write-Host 'FFmpeg is still missing. The menu will be installed, but extraction will not work until you either:' -ForegroundColor Yellow
        Write-Host '  - run:  winget install Gyan.FFmpeg'
        Write-Host "  - or copy ffmpeg.exe and ffprobe.exe into: $InstallDir"
    }
}
else {
    Write-Host 'FFmpeg found.' -ForegroundColor Green
}

# 3. Build the windowless launcher (uses the C# compiler that ships with Windows)
$launcherExe = Join-Path $InstallDir 'ExtractAudioLauncher.exe'
$useLauncher = $false
$csc = @("$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
    "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe") |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if ($csc) {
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

# 4. Register the menu (per-user, HKCU)
$items = @(
    @{ Key = '1_Original'; Label = 'Original quality (no re-encode)'; Mode = 'Original' },
    @{ Key = '2_Mp3'; Label = 'MP3 (320 kbps)'; Mode = 'Mp3' },
    @{ Key = '3_Wav'; Label = 'WAV (24-bit, for editing)'; Mode = 'Wav' }
)
$hkcu = [Microsoft.Win32.Registry]::CurrentUser
foreach ($ext in $Extensions) {
    $root = "Software\Classes\SystemFileAssociations\$ext\shell\$KeyName"
    $hkcu.DeleteSubKeyTree($root, $false)

    $k = $hkcu.CreateSubKey($root)
    $k.SetValue('MUIVerb', $MenuName)
    $k.SetValue('SubCommands', '')
    $k.Close()

    foreach ($it in $items) {
        $sub = "$root\shell\$($it.Key)"
        $sk = $hkcu.CreateSubKey($sub)
        $sk.SetValue('MUIVerb', $it.Label)
        $sk.Close()

        $ck = $hkcu.CreateSubKey("$sub\command")
        $ck.SetValue('', (Get-MenuCommand $it.Mode))
        $ck.Close()
    }
}

Write-Host ''
Write-Host 'Done. Right-click a video file and look for "Extract Audio".' -ForegroundColor Green
Write-Host 'On Windows 11, click "Show more options" (or press Shift+F10) first.'
Write-Host ''
