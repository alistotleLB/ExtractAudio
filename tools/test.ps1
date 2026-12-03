<#
  Quiet tests for Extract Audio. Nothing pops up: the script runs with
  EXTRACTAUDIO_TEST_QUIET=1, which prints its messages instead of showing them.

  Uses the real ExtractAudio.ps1 with the bundled ffmpeg\ffmpeg.exe (build it first with
  tools/build-ffmpeg.sh). Needs a full FFmpeg on PATH (winget install Gyan.FFmpeg) only to
  make the sample videos and to check the results.

    powershell -NoProfile -ExecutionPolicy Bypass -File tools\test.ps1
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\test.ps1 -Only clash
#>
param([string]$Only = '', [switch]$NewSamples)

$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$Script = Join-Path $Root 'ExtractAudio.ps1'
$Work = Join-Path $env:TEMP 'ExtractAudioTests'
$Samples = Join-Path $Work 'samples'
$env:EXTRACTAUDIO_TEST_QUIET = '1'

if (-not (Test-Path (Join-Path $Root 'ffmpeg\ffmpeg.exe'))) { throw 'ffmpeg\ffmpeg.exe is missing: run tools/build-ffmpeg.sh first.' }
$FullFfmpeg = (Get-Command ffmpeg.exe -ErrorAction SilentlyContinue).Source
$FullFfprobe = (Get-Command ffprobe.exe -ErrorAction SilentlyContinue).Source
if (-not $FullFfmpeg -or -not $FullFfprobe) { throw 'A full FFmpeg (with ffprobe) must be on PATH to make samples and check results.' }

$script:Failures = 0
$script:Passes = 0
function Assert([bool]$Ok, [string]$What) {
    if ($Ok) { $script:Passes++ } else { $script:Failures++; Write-Host "  FAIL  $What" -ForegroundColor Red }
}
function Should-Run([string]$Name) { return (-not $Only) -or ($Name -like "*$Only*") }
function New-TestDir([string]$Name) {
    $d = Join-Path $Work "run\$Name"
    if (Test-Path $d) { Remove-Item $d -Recurse -Force }
    New-Item -ItemType Directory -Force $d | Out-Null
    return $d
}
function Invoke-Extract([string]$Mode, [string]$File) {
    return (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Script -Mode $Mode -Path $File) -join ' '
}
function Start-Extract([string]$Mode, [string]$File, [string]$Log) {
    return Start-Process powershell.exe -NoNewWindow -PassThru -RedirectStandardOutput $Log -ArgumentList (
        '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Mode {1} -Path "{2}"' -f $Script, $Mode, $File)
}
function Get-AudioInfo([string]$File) {
    $v = & $FullFfprobe -v error -select_streams a:0 -show_entries stream=codec_name,channels:format=duration -of csv=p=0 $File
    $parts = (($v -join ',') -split ',') | Where-Object { $_ -ne '' }
    return [pscustomobject]@{ Codec = $parts[0]; Channels = [int]$parts[1]; Duration = [double]($parts[-1] -replace 'N/A', '0') }
}
function Get-Outputs([string]$Dir, [string]$Except) {
    return @(Get-ChildItem -LiteralPath $Dir -File | Where-Object { $_.Name -ne $Except })
}

# ---------- sample videos (made once, kept in %TEMP%\ExtractAudioTests\samples) ----------
$sampleSpecs = [ordered]@{
    'mp4_aac.mp4'       = '-c:v libx264 -c:a aac'
    'mp4_aac51.mp4'     = 'SURROUND -c:v libx264 -c:a aac'
    'mov_pcms16be.mov'  = '-c:v libx264 -c:a pcm_s16be'
    'mov_pcms24le.mov'  = '-c:v libx264 -c:a pcm_s24le'
    'mov_pcms32be.mov'  = '-c:v libx264 -c:a pcm_s32be'
    'mov_adpcm.mov'     = '-c:v libx264 -c:a adpcm_ima_qt'
    'mov_alac.mov'      = '-c:v libx264 -c:a alac'
    'm4v_aac.m4v'       = '-c:v libx264 -c:a aac'
    '3gp_aac.3gp'       = '-c:v libx264 -c:a aac -ar 16000'
    'mkv_ac3.mkv'       = 'SURROUND -c:v libx264 -c:a ac3'
    'mkv_eac3.mkv'      = '-c:v libx264 -c:a eac3'
    'mkv_dts.mkv'       = '-c:v libx264 -c:a dca -strict -2'
    'mkv_flac.mkv'      = '-c:v libx264 -c:a flac'
    'mkv_truehd.mkv'    = '-c:v libx264 -c:a truehd -strict -2'
    'mkv_noaudio.mkv'   = 'NOAUDIO -c:v libx264'
    'webm_opus.webm'    = '-c:v libvpx-vp9 -c:a libopus'
    'webm_vorbis.webm'  = '-c:v libvpx -c:a libvorbis'
    'avi_mp3.avi'       = '-c:v mpeg4 -c:a libmp3lame'
    'avi_pcm.avi'       = '-c:v mpeg4 -c:a pcm_s16le'
    'wmv_wmav2.wmv'     = '-c:v wmv2 -c:a wmav2'
    'flv_aac.flv'       = '-c:v libx264 -c:a aac'
    'flv_mp3.flv'       = '-c:v libx264 -c:a libmp3lame -ar 44100'
    'ts_aac.ts'         = '-c:v libx264 -c:a aac'
    'mts_ac3.mts'       = '-c:v libx264 -c:a ac3 -f mpegts'
    'm2ts_pcm.m2ts'     = '-c:v libx264 -c:a pcm_bluray -f mpegts -mpegts_m2ts_mode 1'
    'mxf_pcm24.mxf'     = '-c:v mpeg2video -c:a pcm_s24le'
    'mpg_mp2.mpg'       = '-c:v mpeg2video -c:a mp2'
    'mpeg_mp2.mpeg'     = '-c:v mpeg1video -c:a mp2'
    'vob_ac3.vob'       = '-c:v mpeg2video -c:a ac3 -f vob'
}
function New-Sample([string]$Out, [string]$Spec, [double]$Seconds = 4, [int]$Tone = 440) {
    $video = @('-f', 'lavfi', '-i', "testsrc=d=${Seconds}:s=320x240:r=25")
    $sine = "sine=f=${Tone}:d=${Seconds}:sample_rate=48000"
    $audio = @('-f', 'lavfi', '-i', $sine)
    if ($Spec -like 'SURROUND*') { $audio = @('-f', 'lavfi', '-i', "$sine,pan=5.1|c0=c0|c1=c0|c2=c0|c3=c0|c4=c0|c5=c0") }
    if ($Spec -like 'NOAUDIO*') { $audio = @() }
    $codec = ($Spec -replace '^(SURROUND|NOAUDIO)\s*', '') -split ' '
    & $FullFfmpeg -hide_banner -loglevel error -y @video @audio @codec -shortest $Out
    if (-not (Test-Path $Out)) { throw "Could not make sample $Out" }
}
if ($NewSamples -and (Test-Path $Samples)) { Remove-Item $Samples -Recurse -Force }
New-Item -ItemType Directory -Force $Samples | Out-Null
foreach ($name in $sampleSpecs.Keys) {
    $p = Join-Path $Samples $name
    if (-not (Test-Path $p)) { New-Sample $p $sampleSpecs[$name] }
}
foreach ($s in @(@('interview.mp4', '-c:v libx264 -c:a aac', 20, 440), @('interview.mov', '-c:v libx264 -c:a pcm_s16le', 30, 1000))) {
    $p = Join-Path $Samples $s[0]
    if (-not (Test-Path $p)) { New-Sample $p $s[1] $s[2] $s[3] }
}

$expectOriginal = @{
    'mp4_aac.mp4' = 'm4a aac'; 'mp4_aac51.mp4' = 'm4a aac'; 'mov_pcms16be.mov' = 'wav pcm_s16le'
    'mov_pcms24le.mov' = 'wav pcm_s24le'; 'mov_pcms32be.mov' = 'wav pcm_s32le'; 'mov_adpcm.mov' = 'flac flac'
    'mov_alac.mov' = 'm4a alac'; 'm4v_aac.m4v' = 'm4a aac'; '3gp_aac.3gp' = 'm4a aac'
    'mkv_ac3.mkv' = 'ac3 ac3'; 'mkv_eac3.mkv' = 'eac3 eac3'; 'mkv_dts.mkv' = 'dts dts'; 'mkv_flac.mkv' = 'flac flac'
    'mkv_truehd.mkv' = 'thd truehd'; 'webm_opus.webm' = 'opus opus'; 'webm_vorbis.webm' = 'ogg vorbis'
    'avi_mp3.avi' = 'mp3 mp3'; 'avi_pcm.avi' = 'wav pcm_s16le'; 'wmv_wmav2.wmv' = 'wma wmav2'
    'flv_aac.flv' = 'm4a aac'; 'flv_mp3.flv' = 'mp3 mp3'; 'ts_aac.ts' = 'm4a aac'; 'mts_ac3.mts' = 'ac3 ac3'
    'm2ts_pcm.m2ts' = 'wav pcm_s24le'; 'mxf_pcm24.mxf' = 'wav pcm_s24le'; 'mpg_mp2.mpg' = 'mp2 mp2'
    'mpeg_mp2.mpeg' = 'mp2 mp2'; 'vob_ac3.vob' = 'ac3 ac3'
}

# ---------- formats: every video type x every menu option ----------
if (Should-Run 'formats') {
    Write-Host 'formats: every video type with Original, MP3 and WAV'
    foreach ($name in $expectOriginal.Keys | Sort-Object) {
        foreach ($mode in 'Original', 'Mp3', 'Wav') {
            $d = New-TestDir 'formats'
            Copy-Item (Join-Path $Samples $name) $d
            $msg = Invoke-Extract $mode (Join-Path $d $name)
            $outs = Get-Outputs $d $name
            $want = switch ($mode) { 'Mp3' { 'mp3 mp3' } 'Wav' { 'wav pcm_s24le' } default { $expectOriginal[$name] } }
            if ($outs.Count -ne 1) { Assert $false "$name $mode -> no output ($msg)"; continue }
            $info = Get-AudioInfo $outs[0].FullName
            $got = '{0} {1}' -f $outs[0].Extension.TrimStart('.'), $info.Codec
            Assert ($got -eq $want) "$name $mode -> expected $want, got $got"
            Assert ($msg -like 'DONE:*') "$name $mode -> message: $msg"
            if ($info.Duration -gt 0) { Assert ([Math]::Abs($info.Duration - 4) -lt 0.25) "$name $mode -> duration $($info.Duration)s, expected about 4s" }
            if ($name -eq 'mp4_aac51.mp4') {
                $wantCh = if ($mode -eq 'Mp3') { 2 } else { 6 }
                Assert ($info.Channels -eq $wantCh) "$name $mode -> $($info.Channels) channels, expected $wantCh"
            }
            if ($mode -eq 'Original') {
                # Only a sound type that cannot be copied untouched gets the "saved as FLAC" note
                $wantNote = ($name -eq 'mov_adpcm.mov')
                Assert (($msg -like '*FLAC (lossless)*') -eq $wantNote) "$name -> FLAC note expected: $wantNote, message: $msg"
            }
        }
    }
}

# ---------- errors leave nothing behind ----------
if (Should-Run 'errors') {
    Write-Host 'errors: no audio track, unreadable file'
    $d = New-TestDir 'errors-noaudio'
    Copy-Item (Join-Path $Samples 'mkv_noaudio.mkv') $d
    $msg = Invoke-Extract 'Original' (Join-Path $d 'mkv_noaudio.mkv')
    Assert ($msg -like 'ERROR: This video has no audio track*') "no audio -> message: $msg"
    Assert ((Get-Outputs $d 'mkv_noaudio.mkv').Count -eq 0) 'no audio -> left a file behind'

    $d = New-TestDir 'errors-broken'
    Set-Content -LiteralPath (Join-Path $d 'broken.mp4') -Value 'this is not a video'
    $msg = Invoke-Extract 'Mp3' (Join-Path $d 'broken.mp4')
    Assert ($msg -like 'ERROR: Could not read this file*') "broken file -> message: $msg"
    Assert ((Get-Outputs $d 'broken.mp4').Count -eq 0) 'broken file -> left a file behind'
}

# ---------- names: never overwrite, odd characters ----------
if (Should-Run 'names') {
    Write-Host 'names: existing file kept, odd characters in names'
    $d = New-TestDir 'names-existing'
    Copy-Item (Join-Path $Samples 'mp4_aac.mp4') $d
    Set-Content -LiteralPath (Join-Path $d 'mp4_aac.m4a') -Value 'keep me'
    $msg = Invoke-Extract 'Original' (Join-Path $d 'mp4_aac.mp4')
    Assert ((Get-Content -LiteralPath (Join-Path $d 'mp4_aac.m4a')) -eq 'keep me') 'existing file was changed'
    Assert (Test-Path -LiteralPath (Join-Path $d 'mp4_aac (1).m4a')) "existing file -> no 'mp4_aac (1).m4a' ($msg)"

    $d = New-TestDir 'names-odd'
    $odd = "Take [2] O'Neil - caf$([char]0xE9) & `$test $([char]0x0634).mp4"
    Copy-Item (Join-Path $Samples 'mp4_aac.mp4') (Join-Path $d $odd)
    $msg = Invoke-Extract 'Wav' (Join-Path $d $odd)
    Assert (Test-Path -LiteralPath (Join-Path $d ($odd -replace '\.mp4$', '.wav'))) "odd name -> no output ($msg)"
}

# ---------- clash: two extractions at once must never share a file (audit finding 1) ----------
if (Should-Run 'clash') {
    Write-Host 'clash: same-named videos and the same video, extracted at the same moment'
    foreach ($try in 1..3) {
        $d = New-TestDir "clash-names-$try"
        Copy-Item (Join-Path $Samples 'interview.mp4'), (Join-Path $Samples 'interview.mov') $d
        $a = Start-Extract 'Wav' (Join-Path $d 'interview.mp4') (Join-Path $Work "run\clash-a$try.txt")
        $b = Start-Extract 'Wav' (Join-Path $d 'interview.mov') (Join-Path $Work "run\clash-b$try.txt")
        $a.WaitForExit(); $b.WaitForExit()
        $wavs = @(Get-ChildItem -LiteralPath $d -Filter *.wav)
        $lengths = @($wavs | ForEach-Object { [Math]::Round((Get-AudioInfo $_.FullName).Duration) } | Sort-Object)
        Assert (($wavs.Count -eq 2) -and ($lengths -join ',') -eq '20,30') "try $try same names -> $($wavs.Count) file(s), lengths $($lengths -join ',') (expected 20 and 30 s)"
    }
    $d = New-TestDir 'clash-same'
    Copy-Item (Join-Path $Samples 'interview.mp4') $d
    $a = Start-Extract 'Original' (Join-Path $d 'interview.mp4') (Join-Path $Work 'run\same-a.txt')
    $b = Start-Extract 'Original' (Join-Path $d 'interview.mp4') (Join-Path $Work 'run\same-b.txt')
    $a.WaitForExit(); $b.WaitForExit()
    $m4as = @(Get-ChildItem -LiteralPath $d -Filter *.m4a)
    $good = @($m4as | Where-Object { [Math]::Round((Get-AudioInfo $_.FullName).Duration) -eq 20 })
    Assert (($m4as.Count -eq 2) -and ($good.Count -eq 2)) "same video twice -> $($m4as.Count) file(s), $($good.Count) complete"
}

# ---------- launcher: the real right-click path, and no window may come to the front ----------
if (Should-Run 'launcher') {
    Write-Host 'launcher: built launcher starts the script hidden; nothing takes the foreground'
    $inst = New-TestDir 'launcher-install'
    Copy-Item $Script $inst
    Copy-Item (Join-Path $Root 'ffmpeg') $inst -Recurse
    $csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
    & $csc /nologo /target:winexe "/out:$inst\ExtractAudioLauncher.exe" (Join-Path $Root 'ExtractAudioLauncher.cs') | Out-Null
    Assert ($LASTEXITCODE -eq 0) 'launcher did not compile'

    Add-Type -Namespace EaTest -Name User32 -MemberDefinition @'
[DllImport("user32.dll")] public static extern System.IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h, out uint pid);
'@
    $d = New-TestDir 'launcher-video'
    Copy-Item (Join-Path $Samples 'mp4_aac.mp4') $d
    $started = Get-Date
    Start-Process (Join-Path $inst 'ExtractAudioLauncher.exe') -ArgumentList ('Mp3 "{0}"' -f (Join-Path $d 'mp4_aac.mp4'))
    $stolen = @()
    $mp3 = Join-Path $d 'mp4_aac.mp3'
    $deadline = (Get-Date).AddSeconds(30)
    while (((Get-Date) -lt $deadline) -and -not ((Test-Path $mp3) -and ((Get-Item $mp3).Length -gt 1000))) {
        $fgPid = [uint32]0
        [void][EaTest.User32]::GetWindowThreadProcessId([EaTest.User32]::GetForegroundWindow(), [ref]$fgPid)
        $p = Get-Process -Id $fgPid -ErrorAction SilentlyContinue
        if ($p -and $p.StartTime -gt $started) { $stolen += $p.ProcessName }
        Start-Sleep -Milliseconds 50
    }
    Start-Sleep -Milliseconds 500
    Assert (Test-Path (Join-Path $d 'mp4_aac.mp3')) 'launcher -> no MP3 made within 30 s'
    Assert ($stolen.Count -eq 0) "launcher -> a new window came to the front: $(($stolen | Sort-Object -Unique) -join ', ')"
}

Write-Host ''
if ($script:Failures -eq 0) { Write-Host "All $($script:Passes) checks passed." -ForegroundColor Green; exit 0 }
Write-Host "$($script:Failures) of $($script:Passes + $script:Failures) checks failed." -ForegroundColor Red
exit 1
