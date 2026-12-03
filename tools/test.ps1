<#
  Quiet tests for Extract Audio. Nothing pops up: the script runs with
  EXTRACTAUDIO_TEST_QUIET=1, which prints its messages instead of showing them.

  Uses the real ExtractAudio.ps1 with the bundled ffmpeg\ffmpeg.exe (build it first with
  tools/build-ffmpeg.sh). Needs a full FFmpeg on PATH (winget install Gyan.FFmpeg) only to
  make the sample videos and to check the results.

    powershell -NoProfile -ExecutionPolicy Bypass -File tools\test.ps1
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\test.ps1 -Only clash

  The registry group works only under HKCU\Software\ExtractAudioTests (made and removed by the
  test), never the real menu keys. The dialog group draws the dialog into PNG files in
  %TEMP%\ExtractAudioTests\dialog without showing a window. The installer group runs the real
  dist\ExtractAudio-Setup.exe (build it with tools\build-installer.ps1) silently into a test
  folder, with the menu and "Installed apps" entry under HKCU\Software\ExtractAudioTests.
#>
param([string]$Only = '', [switch]$NewSamples)
# Groups: formats, errors, names, clash, batch, launcher, registry, dialog, installer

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
function Invoke-Batch([string]$Mode, [string[]]$Files, [string]$ListPath) {
    [System.IO.File]::WriteAllLines($ListPath, $Files, (New-Object System.Text.UTF8Encoding($false)))
    return @(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Script -Mode $Mode -ListFile $ListPath)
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
    Assert ($msg -like "ERROR: Couldn't extract the audio | mkv_noaudio.mkv: This video has no audio track.*") "no audio -> message: $msg"
    Assert ((Get-Outputs $d 'mkv_noaudio.mkv').Count -eq 0) 'no audio -> left a file behind'

    $d = New-TestDir 'errors-broken'
    Set-Content -LiteralPath (Join-Path $d 'broken.mp4') -Value 'this is not a video'
    $msg = Invoke-Extract 'Mp3' (Join-Path $d 'broken.mp4')
    Assert ($msg -like "ERROR: Couldn't extract the audio | broken.mp4: Couldn't read this file*") "broken file -> message: $msg"
    Assert ($msg -notlike "*$d*") "broken file -> the detail repeats the full path: $msg"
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

# ---------- batch: several videos in one run, one summary (audit finding 5) ----------
if (Should-Run 'batch') {
    Write-Host 'batch: a list of videos is done in one run with one summary'
    $d = New-TestDir 'batch-mixed'
    Copy-Item (Join-Path $Samples 'interview.mp4'), (Join-Path $Samples 'interview.mov'), (Join-Path $Samples 'mkv_noaudio.mkv'), (Join-Path $Samples 'mov_adpcm.mov') $d
    $files = @('interview.mp4', 'interview.mov', 'mkv_noaudio.mkv', 'mov_adpcm.mov', 'gone.mp4') | ForEach-Object { Join-Path $d $_ }
    $list = Join-Path $Work 'run\batch-list.txt'
    $out = Invoke-Batch 'Original' $files $list
    $summary = @($out | Where-Object { $_ -like 'DONE:*' -or $_ -like 'ERROR:*' })
    Assert ($summary.Count -eq 1) "mixed batch -> $($summary.Count) summaries (expected 1): $($out -join ' / ')"
    Assert ($summary[0] -like "ERROR: Couldn't extract the audio from 2 of 5 videos | The other 3 were saved next to their videos. 1 saved as FLAC (lossless).*") "mixed batch -> summary: $($summary[0])"
    Assert ($summary[0] -like '*mkv_noaudio.mkv: This video has no audio track.*' -and $summary[0] -like '*gone.mp4: This file no longer exists.*') "mixed batch -> failures not named: $($summary[0])"
    Assert (@($out | Where-Object { $_ -like 'FILE OK:*' }).Count -eq 3) "mixed batch -> expected 3 FILE OK lines: $($out -join ' / ')"
    Assert ((Test-Path -LiteralPath (Join-Path $d 'interview.m4a')) -and (Test-Path -LiteralPath (Join-Path $d 'interview.wav')) -and (Test-Path -LiteralPath (Join-Path $d 'mov_adpcm.flac'))) 'mixed batch -> missing outputs'
    Assert (@(Get-ChildItem -LiteralPath $d -File).Count -eq 7) "mixed batch -> expected 4 videos + 3 audio files, found $(@(Get-ChildItem -LiteralPath $d -File).Count)"
    Assert (-not (Test-Path -LiteralPath $list)) 'mixed batch -> list file was not deleted'

    $d = New-TestDir 'batch-ok'
    foreach ($n in 1..4) { Copy-Item (Join-Path $Samples 'mp4_aac.mp4') (Join-Path $d "clip$n.mp4") }
    $out = Invoke-Batch 'Mp3' (@(1..4) | ForEach-Object { Join-Path $d "clip$_.mp4" }) $list
    $summary = @($out | Where-Object { $_ -like 'DONE:*' -or $_ -like 'ERROR:*' })
    Assert (($summary.Count -eq 1) -and ($summary[0] -like 'DONE: Audio extracted from 4 videos | clip1.mp3, clip2.mp3 and 2 more | SHOW: extractaudio-show:*')) "ok batch -> summary: $($summary -join ' / ')"
    Assert (@(Get-ChildItem -LiteralPath $d -Filter *.mp3).Count -eq 4) 'ok batch -> expected 4 MP3s'
}

# ---------- launcher: the real right-click path, and no window may come to the front ----------
if (Should-Run 'launcher') {
    Write-Host 'launcher: 20 launchers at once (as Explorer does) make one batch; nothing takes the foreground'
    $inst = New-TestDir 'launcher-install'
    Copy-Item $Script $inst
    Copy-Item (Join-Path $Root 'ffmpeg') $inst -Recurse
    $launcher = Join-Path $inst 'ExtractAudioLauncher.exe'
    $csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
    & $csc /nologo /target:winexe "/out:$launcher" (Join-Path $Root 'ExtractAudioLauncher.cs') | Out-Null
    Assert ($LASTEXITCODE -eq 0) 'launcher did not compile'

    Add-Type -Namespace EaTest -Name User32 -MemberDefinition @'
[DllImport("user32.dll")] public static extern System.IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h, out uint pid);
'@
    $log = Join-Path $Work 'run\launcher-log.txt'
    if (Test-Path $log) { Remove-Item $log }
    $env:EXTRACTAUDIO_TEST_LOG = $log
    try {
        $d = New-TestDir 'launcher-video'
        $videos = foreach ($n in 1..20) { $f = Join-Path $d ('clip {0:00}.mp4' -f $n); Copy-Item (Join-Path $Samples 'mp4_aac.mp4') $f; $f }
        $started = Get-Date
        foreach ($v in $videos) { Start-Process $launcher -ArgumentList ('Mp3 "{0}"' -f $v) }
        $stolen = @()
        $deadline = (Get-Date).AddSeconds(120)
        while (((Get-Date) -lt $deadline) -and -not ((Test-Path $log) -and (Select-String -LiteralPath $log -Pattern '^(DONE|ERROR):' -Quiet))) {
            $fgPid = [uint32]0
            [void][EaTest.User32]::GetWindowThreadProcessId([EaTest.User32]::GetForegroundWindow(), [ref]$fgPid)
            $p = Get-Process -Id $fgPid -ErrorAction SilentlyContinue
            if ($p -and $p.StartTime -gt $started) { $stolen += $p.ProcessName }
            Start-Sleep -Milliseconds 50
        }
        Start-Sleep -Seconds 2   # a second, wrong summary would arrive in this time
        $lines = if (Test-Path $log) { @(Get-Content -LiteralPath $log -Encoding UTF8) } else { @() }
        $summaries = @($lines | Where-Object { $_ -match '^(DONE|ERROR):' })
        Assert ($summaries.Count -eq 1) "20 launchers -> $($summaries.Count) summaries, expected 1: $($summaries -join ' / ')"
        Assert ($summaries[0] -like 'DONE: Audio extracted from 20 videos | clip 01.mp3, clip 02.mp3 and 18 more*') "20 launchers -> summary: $($summaries[0])"
        Assert (@(Get-ChildItem -LiteralPath $d -Filter *.mp3).Count -eq 20) "20 launchers -> $(@(Get-ChildItem -LiteralPath $d -Filter *.mp3).Count) MP3s, expected 20"
        Assert ($stolen.Count -eq 0) "launcher -> a new window came to the front: $(($stolen | Sort-Object -Unique) -join ', ')"

        # Clicking the notification: the launcher's Show command gets the summary's link
        $link = ($summaries[0] -split ' \| SHOW: ')[-1]
        Remove-Item $log
        $p = Start-Process $launcher -ArgumentList ('Show "{0}"' -f $link) -PassThru -Wait
        $shown = if (Test-Path $log) { (Get-Content -LiteralPath $log -Encoding UTF8) -join '' } else { '' }
        Assert (($p.ExitCode -eq 0) -and ($shown -eq ('SHOW: explorer.exe /select,"{0}"' -f (Join-Path $d 'clip 01.mp3')))) "show link -> exit $($p.ExitCode), '$shown'"
        foreach ($bad in 'https://example.com/x', 'extractaudio-show:relative\file.mp3', 'extractaudio-show:C%3A%5Cnope%5Cnope%5Cx.mp3') {
            if (Test-Path $log) { Remove-Item $log }
            $p = Start-Process $launcher -ArgumentList ('Show "{0}"' -f $bad) -PassThru -Wait
            Assert (($p.ExitCode -ne 0) -and -not (Test-Path $log)) "show link '$bad' -> should do nothing, exit $($p.ExitCode)"
        }
    }
    finally { Remove-Item Env:\EXTRACTAUDIO_TEST_LOG -ErrorAction SilentlyContinue }
}

# ---------- registry: clean-up finds every menu key (audit finding 4), on a test key only ----------
if (Should-Run 'registry') {
    Write-Host 'registry: install and clean-up logic, under HKCU\Software\ExtractAudioTests'
    . (Join-Path $Root 'MenuRegistry.ps1')
    $testRoot = 'Software\ExtractAudioTests\Classes'
    $hk = [Microsoft.Win32.Registry]::CurrentUser
    $hk.DeleteSubKeyTree('Software\ExtractAudioTests', $false)
    try {
        $items = @(@{ Key = '1_Original'; Label = 'Original'; Command = 'cmd-original' }, @{ Key = '2_Mp3'; Label = 'MP3'; Command = 'cmd-mp3' })
        Add-ExtractAudioMenu @('.mp4', '.mkv') $items $testRoot
        Add-ExtractAudioMenu @('.oldtype') $items $testRoot     # a type an older install had, no longer on the list
        Add-ExtractAudioNotifications 'C:\x\ExtractAudioLauncher.exe' 'C:\x\icon.png' $testRoot
        $other = $hk.CreateSubKey("$testRoot\SystemFileAssociations\.mp4\shell\OtherApp"); $other.Close()
        $plain = $hk.CreateSubKey("$testRoot\SystemFileAssociations\.txt\shell\Edit"); $plain.Close()

        $menu = $hk.OpenSubKey("$testRoot\SystemFileAssociations\.mp4\shell\ExtractAudio")
        Assert ($menu.GetValue('MultiSelectModel') -eq 'Player') 'menu -> MultiSelectModel=Player missing on the menu'
        $menu.Close()
        $sub = $hk.OpenSubKey("$testRoot\SystemFileAssociations\.mp4\shell\ExtractAudio\shell\2_Mp3")
        Assert ($sub.GetValue('MultiSelectModel') -eq 'Player') 'menu -> MultiSelectModel=Player missing on a menu item'
        $sub.Close()
        $cmd = $hk.OpenSubKey("$testRoot\extractaudio-show\shell\open\command")
        Assert ($cmd.GetValue('') -eq '"C:\x\ExtractAudioLauncher.exe" Show "%1"') "show link -> command is '$($cmd.GetValue(''))'"
        $cmd.Close()

        $removed = @(Remove-ExtractAudioRegistry $testRoot) | Sort-Object
        Assert (($removed -join ',') -eq '.mkv,.mp4,.oldtype') "clean-up -> removed from '$($removed -join ',')', expected .mkv,.mp4,.oldtype"
        foreach ($t in '.mp4', '.mkv', '.oldtype') {
            Assert ($null -eq $hk.OpenSubKey("$testRoot\SystemFileAssociations\$t\shell\ExtractAudio")) "clean-up -> menu left on $t"
        }
        Assert ($null -ne $hk.OpenSubKey("$testRoot\SystemFileAssociations\.mp4\shell\OtherApp")) "clean-up -> another app's menu was removed"
        Assert ($null -ne $hk.OpenSubKey("$testRoot\SystemFileAssociations\.txt\shell\Edit")) 'clean-up -> an unrelated key was removed'
        Assert ($null -eq $hk.OpenSubKey("$testRoot\extractaudio-show")) 'clean-up -> show link left behind'
        Assert ($null -eq $hk.OpenSubKey("$testRoot\AppUserModelId\ExtractAudio")) 'clean-up -> notification name left behind'
        Assert (@(Remove-ExtractAudioRegistry $testRoot).Count -eq 0) 'clean-up -> a second run should find nothing'
        Assert (@(Remove-ExtractAudioRegistry 'Software\ExtractAudioTests\Missing').Count -eq 0) 'clean-up -> fails when nothing was ever installed'
    }
    finally { $hk.DeleteSubKeyTree('Software\ExtractAudioTests', $false) }

    # The video-type list lives only in Install.ps1
    Assert (-not (Select-String -LiteralPath (Join-Path $Root 'Uninstall.ps1') -Pattern '\.mp4|\$Extensions' -Quiet)) 'Uninstall.ps1 still has its own video-type list'
}

# ---------- dialog: drawn into images, never shown; no Windows message box anywhere ----------
if (Should-Run 'dialog') {
    Write-Host 'dialog: own dialog draws in light and dark; no system message box is used'
    $shots = Join-Path $Work 'dialog'
    if (Test-Path $shots) { Remove-Item $shots -Recurse -Force }
    New-Item -ItemType Directory -Force $shots | Out-Null
    $render = {
        param($Root, $Shots)
        Add-Type -Path (Join-Path $Root 'ExtractAudioDialog.cs') -ReferencedAssemblies System.Windows.Forms, System.Drawing
        $R = [ExtractAudio.ReportDialog]
        $long = 'Interview with the head of production for the documentary series, take 3 final FINAL.mp4'
        $R::RenderToPng("$Shots\single.png", "Couldn't extract the audio", '', @('Interview_take3.mp4'), @('This video has no audio track.'), @(''), $false, 1.0, $false)
        $R::RenderToPng("$Shots\batch-dark.png", "Couldn't extract the audio from 9 of 40 videos", 'The other 31 were saved next to their videos.',
            @((1..8 | ForEach-Object { "clip_$_.mts" }) + $long), @((1..9) | ForEach-Object { 'This video has no audio track.' }), @((1..9) | ForEach-Object { '' }), $true, 2.0, $true)
        $R::RenderToPng("$Shots\message-only.png", 'FFmpeg is missing', 'Extract Audio needs FFmpeg to work. Install Extract Audio again to put it back.', @(), @(), @(), $false, 1.5, $false)
    }
    $job = Start-Job -ScriptBlock $render -ArgumentList $Root, $shots   # its own process, so the test can rebuild the class
    $null = Wait-Job $job -Timeout 60
    $err = (Receive-Job $job 2>&1 | Out-String).Trim()
    Remove-Job $job -Force
    Assert ($err -eq '') "dialog -> could not draw: $err"
    foreach ($png in 'single.png', 'batch-dark.png', 'message-only.png') {
        $f = Join-Path $shots $png
        Assert ((Test-Path $f) -and ((Get-Item $f).Length -gt 2000)) "dialog -> $png not drawn"
    }
    if (Test-Path (Join-Path $shots 'batch-dark.png')) {
        Add-Type -AssemblyName System.Drawing
        $img = [System.Drawing.Image]::FromFile((Join-Path $shots 'batch-dark.png'))
        Assert (($img.Width -eq 960) -and ($img.Height -lt 1600)) "dialog -> 40-video report is $($img.Width)x$($img.Height): the list should scroll, not grow"
        $img.Dispose()
    }
    foreach ($f in 'ExtractAudio.ps1', 'ExtractAudioDialog.cs', 'ExtractAudioLauncher.cs') {
        Assert (-not (Select-String -LiteralPath (Join-Path $Root $f) -Pattern 'MessageBox\]?::Show|MessageBox\.Show' -Quiet)) "$f uses the Windows message box"
    }
}

# ---------- installer: the real setup program, silently, into a test folder and test registry key ----------
if (Should-Run 'installer') {
    Write-Host 'installer: silent install over an old copy, one extraction through it, silent uninstall (test key only)'
    $setup = Join-Path $Root 'dist\ExtractAudio-Setup.exe'
    if (-not (Test-Path $setup)) { throw 'dist\ExtractAudio-Setup.exe is missing: run tools\build-installer.ps1 first.' }
    $version = (Get-Content (Join-Path $Root 'VERSION') -TotalCount 1).Trim()
    $hk = [Microsoft.Win32.Registry]::CurrentUser
    $testRoot = 'Software\ExtractAudioTests\Classes'
    $testUninst = 'Software\ExtractAudioTests\Uninstall\ExtractAudio'
    function Get-RegValue([string]$Path, [string]$Name) {
        $k = $hk.OpenSubKey($Path)
        if (-not $k) { return $null }
        try { return $k.GetValue($Name) } finally { $k.Close() }
    }
    # The real menu and "Installed apps" entry must be exactly the same afterwards
    $realKeys = { @((Get-RegValue 'Software\Classes\SystemFileAssociations\.mp4\shell\ExtractAudio\shell\2_Mp3\command' ''),
        (Get-RegValue 'Software\Microsoft\Windows\CurrentVersion\Uninstall\ExtractAudio' 'DisplayVersion')) -join '|' }
    $before = & $realKeys

    if (-not ('EaTest.User32' -as [type])) {
        Add-Type -Namespace EaTest -Name User32 -MemberDefinition @'
[DllImport("user32.dll")] public static extern System.IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h, out uint pid);
'@
    }
    $script:Stolen = @()
    $started = Get-Date
    function Watch-Foreground([scriptblock]$Done, [int]$Seconds) {
        $deadline = (Get-Date).AddSeconds($Seconds)
        while (((Get-Date) -lt $deadline) -and -not (& $Done)) {
            $fgPid = [uint32]0
            [void][EaTest.User32]::GetWindowThreadProcessId([EaTest.User32]::GetForegroundWindow(), [ref]$fgPid)
            $fp = Get-Process -Id $fgPid -ErrorAction SilentlyContinue
            if ($fp -and $fp.StartTime -gt $started) { $script:Stolen += $fp.ProcessName }
            Start-Sleep -Milliseconds 50
        }
    }

    $target = Join-Path $Work 'run\installer target'   # a space in the folder name, as in many user names
    if (Test-Path $target) { Remove-Item $target -Recurse -Force }
    $hk.DeleteSubKeyTree('Software\ExtractAudioTests', $false)
    $env:EXTRACTAUDIO_TEST_REGROOT = $testRoot
    $log = Join-Path $Work 'run\installer-log.txt'
    if (Test-Path $log) { Remove-Item $log }
    $env:EXTRACTAUDIO_TEST_LOG = $log
    try {
        # An older copy made by Install.cmd: the setup must replace it
        New-Item -ItemType Directory -Force $target | Out-Null
        Set-Content -LiteralPath (Join-Path $target 'ExtractAudioLauncher.cs') -Value '// old'
        foreach ($round in 1, 2) {   # the second round installs over the first, as an update does
            $p = Start-Process $setup -ArgumentList '/S', "/D=$target" -PassThru
            Watch-Foreground { $p.HasExited } 120
            Assert ($p.HasExited -and $p.ExitCode -eq 0) "silent install (round $round) -> exit $($p.ExitCode)"
        }
        $launcher = Join-Path $target 'ExtractAudioLauncher.exe'
        foreach ($f in 'ExtractAudio.ps1', 'ExtractAudioLauncher.exe', 'MenuRegistry.ps1', 'ffmpeg\ffmpeg.exe', 'ffmpeg\COPYING.LGPLv2.1', 'icon.ico', 'icon.png', 'LICENSE.txt', 'Uninstall Extract Audio.exe') {
            Assert (Test-Path -LiteralPath (Join-Path $target $f)) "install -> $f missing"
        }
        Assert (-not (Test-Path -LiteralPath (Join-Path $target 'ExtractAudioLauncher.cs'))) 'install -> the old launcher source was left behind'
        $cmd = Get-RegValue "$testRoot\SystemFileAssociations\.mp4\shell\ExtractAudio\shell\2_Mp3\command" ''
        Assert ($cmd -eq ('"{0}" Mp3 "%1"' -f $launcher)) "install -> MP3 menu command is '$cmd'"
        Assert ($null -ne (Get-RegValue "$testRoot\SystemFileAssociations\.vob\shell\ExtractAudio" 'MUIVerb')) 'install -> menu missing on .vob'
        $show = Get-RegValue "$testRoot\extractaudio-show\shell\open\command" ''
        Assert ($show -eq ('"{0}" Show "%1"' -f $launcher)) "install -> show link is '$show'"
        Assert ((Get-RegValue $testUninst 'DisplayVersion') -eq $version) "install -> Installed apps shows version '$(Get-RegValue $testUninst 'DisplayVersion')', expected $version"
        Assert ((Get-RegValue $testUninst 'DisplayName') -eq 'Extract Audio') 'install -> Installed apps name'
        Assert ((Get-RegValue $testUninst 'UninstallString') -eq ('"{0}"' -f (Join-Path $target 'Uninstall Extract Audio.exe'))) 'install -> uninstall command'

        # One real extraction through the installed copy, as the menu would start it
        $d = New-TestDir 'installer-video'
        $video = Join-Path $d 'Interview take 1.mp4'
        Copy-Item (Join-Path $Samples 'mp4_aac.mp4') $video
        Start-Process $launcher -ArgumentList ('Mp3 "{0}"' -f $video)
        Watch-Foreground { (Test-Path $log) -and (Select-String -LiteralPath $log -Pattern '^(DONE|ERROR):' -Quiet) } 60
        $summary = @(if (Test-Path $log) { Get-Content -LiteralPath $log -Encoding UTF8 | Where-Object { $_ -match '^(DONE|ERROR):' } })
        Assert (($summary.Count -eq 1) -and ($summary[0] -like 'DONE: Audio extracted |*')) "installed copy -> summary: $($summary -join ' / ')"
        Assert (Test-Path -LiteralPath (Join-Path $d 'Interview take 1.mp3')) 'installed copy -> no MP3 saved'

        # Silent uninstall: it copies itself to %TEMP% and runs from there, so wait for the folder to go
        Start-Process (Join-Path $target 'Uninstall Extract Audio.exe') -ArgumentList '/S' -Wait
        Watch-Foreground { -not (Test-Path -LiteralPath $target) } 60
        Assert (-not (Test-Path -LiteralPath $target)) "uninstall -> folder left: $(@(Get-ChildItem -LiteralPath $target -Recurse -ErrorAction SilentlyContinue).Name -join ', ')"
        Assert ($null -eq (Get-RegValue "$testRoot\SystemFileAssociations\.mp4\shell\ExtractAudio" 'MUIVerb')) 'uninstall -> menu left on .mp4'
        Assert ($null -eq $hk.OpenSubKey("$testRoot\extractaudio-show")) 'uninstall -> show link left'
        Assert ($null -eq $hk.OpenSubKey($testUninst)) 'uninstall -> Installed apps entry left'
        Assert (Test-Path -LiteralPath (Join-Path $d 'Interview take 1.mp3')) 'uninstall -> removed an extracted file'
        Assert ($script:Stolen.Count -eq 0) "installer -> a new window came to the front: $(($script:Stolen | Sort-Object -Unique) -join ', ')"
    }
    finally {
        Remove-Item Env:\EXTRACTAUDIO_TEST_REGROOT, Env:\EXTRACTAUDIO_TEST_LOG -ErrorAction SilentlyContinue
        $hk.DeleteSubKeyTree('Software\ExtractAudioTests', $false)
    }
    Assert ((& $realKeys) -eq $before) 'installer test -> the real menu or Installed apps entry changed'
}

Write-Host ''
if ($script:Failures -eq 0) { Write-Host "All $($script:Passes) checks passed." -ForegroundColor Green; exit 0 }
Write-Host "$($script:Failures) of $($script:Passes + $script:Failures) checks failed." -ForegroundColor Red
exit 1
