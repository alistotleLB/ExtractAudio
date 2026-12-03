# Removes the "Extract Audio" right-click menu and its files.
$ErrorActionPreference = 'Stop'

$Extensions = @('.mp4', '.mkv', '.mov', '.avi', '.wmv', '.flv', '.webm', '.m4v',
    '.mts', '.m2ts', '.mxf', '.ts', '.3gp', '.mpg', '.mpeg', '.vob')
$InstallDir = Join-Path $env:LOCALAPPDATA 'ExtractAudioMenu'

$hkcu = [Microsoft.Win32.Registry]::CurrentUser
foreach ($ext in $Extensions) {
    $hkcu.DeleteSubKeyTree("Software\Classes\SystemFileAssociations\$ext\shell\ExtractAudio", $false)
}

if (Test-Path -LiteralPath $InstallDir) {
    Remove-Item -LiteralPath $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host 'Extract Audio has been removed. (FFmpeg itself was left alone.)' -ForegroundColor Green
Write-Host ''
