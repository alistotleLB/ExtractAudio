<#
  Builds the setup program: dist\ExtractAudio-Setup.exe (the name stays the same for every
  version, so the README's download link always gets the newest one).

    powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-installer.ps1

  Needs ffmpeg\ffmpeg.exe (tools/build-ffmpeg.sh) and NSIS's makensis: either on PATH, or from
  MSYS2 (pacman -S mingw-w64-ucrt-x86_64-nsis in the UCRT64 shell). Nothing is installed and no
  window opens; tools\test.ps1 -Only installer then tests the result.
#>
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$Dist = Join-Path $Root 'dist'
$Stage = Join-Path $Dist 'stage'
$Art = Join-Path $Dist 'art'
$Out = Join-Path $Dist 'ExtractAudio-Setup.exe'
$version = (Get-Content -LiteralPath (Join-Path $Root 'VERSION') -TotalCount 1).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "VERSION should look like 1.2.3, not '$version'." }

$ffmpeg = Join-Path $Root 'ffmpeg\ffmpeg.exe'
if (-not (Test-Path -LiteralPath $ffmpeg)) { throw 'ffmpeg\ffmpeg.exe is missing: run tools/build-ffmpeg.sh first.' }

$makensis = (Get-Command makensis.exe -ErrorAction SilentlyContinue).Source
if (-not $makensis) {
    $m = Join-Path $env:USERPROFILE 'msys64\ucrt64\bin\makensis.exe'
    if (Test-Path -LiteralPath $m) { $makensis = $m }
}
if (-not $makensis) { throw 'makensis not found: in the MSYS2 UCRT64 shell run  pacman -S mingw-w64-ucrt-x86_64-nsis' }

Write-Host "Building Extract Audio $version setup"
if (Test-Path -LiteralPath $Dist) { Remove-Item -LiteralPath $Dist -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Stage, (Join-Path $Stage 'ffmpeg') | Out-Null

# 1. The files that get installed
foreach ($f in 'ExtractAudio.ps1', 'ExtractAudioDialog.cs', 'MenuRegistry.ps1', 'Install.ps1', 'Uninstall.ps1', 'VERSION', 'icon.png') {
    Copy-Item -LiteralPath (Join-Path $Root $f) -Destination $Stage
}
Copy-Item -LiteralPath (Join-Path $Root 'LICENSE') -Destination (Join-Path $Stage 'LICENSE.txt')
Copy-Item -Path (Join-Path $Root 'ffmpeg\*') -Destination (Join-Path $Stage 'ffmpeg')

# 2. Artwork drawn from the app's mark (in its own process, so a rebuild never meets an old copy)
$job = Start-Job -ScriptBlock {
    param($Root, $Art)
    Add-Type -Path (Join-Path $Root 'ExtractAudioDialog.cs'), (Join-Path $Root 'installer\InstallerArt.cs') -ReferencedAssemblies System.Windows.Forms, System.Drawing
    [ExtractAudio.InstallerArt]::Save($Art)
} -ArgumentList $Root, $Art
$null = Wait-Job $job -Timeout 120
$err = (Receive-Job $job 2>&1 | Out-String).Trim()
Remove-Job $job -Force
if ($err -or -not (Test-Path -LiteralPath (Join-Path $Art 'icon.ico'))) { throw "Could not draw the setup artwork: $err" }
Copy-Item -LiteralPath (Join-Path $Art 'icon.ico') -Destination $Stage

# 3. The windowless launcher, built now so the setup program needs no compiler
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
& $csc /nologo /target:winexe /optimize+ "/out:$(Join-Path $Stage 'ExtractAudioLauncher.exe')" "/win32icon:$(Join-Path $Art 'icon.ico')" (Join-Path $Root 'ExtractAudioLauncher.cs') | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'The launcher did not compile.' }

# 4. The setup program
$env:PATH = (Split-Path $makensis) + ';' + $env:PATH   # MSYS2's makensis needs its own DLLs
& $makensis /V2 /INPUTCHARSET UTF8 "/DVERSION=$version" "/DSTAGE=$Stage" "/DART=$Art" "/DOUTFILE=$Out" (Join-Path $Root 'installer\ExtractAudio.nsi')
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $Out)) { throw 'makensis failed.' }

$mb = [math]::Round((Get-Item -LiteralPath $Out).Length / 1MB, 1)
Write-Host "Built $Out ($mb MB)" -ForegroundColor Green
