# Removes the "Extract Audio" right-click menu and its files.
#   -KeepFiles: only removes the menu; the setup program's uninstaller then removes the files.
param([switch]$KeepFiles)
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'MenuRegistry.ps1')
$InstallDir = Join-Path $env:LOCALAPPDATA 'ExtractAudioMenu'

# The menu is removed from every file type it is on, not only today's list
$types = @(Remove-ExtractAudioRegistry)
if ($KeepFiles) {
    Write-Host "The menu was removed from $($types.Count) file type(s)."
    exit 0
}

$leftOver = @()
if (Test-Path -LiteralPath $InstallDir) {
    Remove-Item -LiteralPath $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $InstallDir) {
        $leftOver = @(Get-ChildItem -LiteralPath $InstallDir -Recurse -File -ErrorAction SilentlyContinue)
    }
}

Write-Host ''
if ($types.Count -gt 0) {
    Write-Host "The menu was removed from $($types.Count) file type(s)." -ForegroundColor Green
}
else {
    Write-Host 'The menu was not installed.' -ForegroundColor Green
}
if (Test-Path -LiteralPath $InstallDir) {
    Write-Host ''
    Write-Host 'Some files could not be removed because they are in use:' -ForegroundColor Yellow
    $leftOver | Select-Object -First 10 | ForEach-Object { Write-Host "  $($_.FullName)" }
    if ($leftOver.Count -gt 10) { Write-Host "  ...and $($leftOver.Count - 10) more" }
    Write-Host 'Wait for any extraction to finish (or restart Windows), then run Uninstall.cmd again.'
}
else {
    Write-Host 'Extract Audio has been removed, including its own copy of FFmpeg.' -ForegroundColor Green
    Write-Host 'An FFmpeg you installed separately (for example with winget) was left alone.'
}
Write-Host ''
