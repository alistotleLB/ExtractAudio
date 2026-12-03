<#
  Extract Audio
  Extracts the first audio track of one or more video files and saves each as a separate
  audio file next to its video. Called from the Explorer right-click menu, through
  ExtractAudioLauncher.exe, which gathers all selected videos into one list file.

  Modes:
    Original - copy the audio stream as-is (no re-encode, no quality loss, very fast).
               If that is impossible, it is saved as lossless FLAC and the summary says so.
    Mp3      - encode to MP3, 320 kbps
    Wav      - encode to 24-bit PCM WAV (handy for editing)

  Videos are done one after another; a batch shows a progress notification, then one summary:
  a notification when everything worked, Extract Audio's own dialog (ExtractAudioDialog.cs)
  when something didn't.

  Tests set EXTRACTAUDIO_TEST_QUIET=1: messages are then printed (and added to the file in
  EXTRACTAUDIO_TEST_LOG, if set) instead of shown, so nothing pops up while testing.
#>
param(
    [string[]]$Path = @(),
    [string]$ListFile = '',
    [ValidateSet('Original', 'Mp3', 'Wav')][string]$Mode = 'Original'
)

$ErrorActionPreference = 'Stop'
$script:Quiet = ($env:EXTRACTAUDIO_TEST_QUIET -eq '1')
$script:AppId = 'ExtractAudio'                 # registered by Install.ps1 (MenuRegistry.ps1)
$script:ShowLink = 'extractaudio-show:'        # clicking the notification opens this link
$script:ToastTag = "batch$PID"
$script:ToastGroup = 'extractaudio'
$script:ToastSeq = 0
$script:Toasts = $null                         # the notifier, when Extract Audio is installed

if (-not $script:Quiet) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    if (Test-Path -LiteralPath "HKCU:\Software\Classes\AppUserModelId\$script:AppId") {
        try {
            $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
            $null = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
            $script:Toasts = [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($script:AppId)
        }
        catch { $script:Toasts = $null }
    }
}

# ---------- messages ----------

function Write-TestReport([string]$Line) {
    Write-Output $Line
    if ($env:EXTRACTAUDIO_TEST_LOG) {
        [System.IO.File]::AppendAllText($env:EXTRACTAUDIO_TEST_LOG, $Line + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
    }
}

function ConvertTo-XmlText([string]$s) { return [System.Security.SecurityElement]::Escape($s) }

function Get-ShowLink([string]$File) { return $script:ShowLink + [Uri]::EscapeDataString($File) }

function Show-InFolder([string]$File) {
    if (-not $File) { return }
    Start-Process explorer.exe -ArgumentList ('/select,"{0}"' -f $File)
}

function New-ProgressData([int]$Done, [int]$Count, [string]$Name) {
    $script:ToastSeq++
    $d = New-Object 'System.Collections.Generic.Dictionary[string,string]'
    $d['value'] = ([double]$Done / $Count).ToString([System.Globalization.CultureInfo]::InvariantCulture)
    $d['count'] = "$Done of $Count done"
    $d['file'] = $Name
    return New-Object Windows.UI.Notifications.NotificationData -ArgumentList $d, ([uint32]$script:ToastSeq)
}

# A silent notification with a progress bar, for batches. The summary replaces it.
function Start-Progress([int]$Count, [string]$FirstName) {
    if (-not $script:Toasts) { return }
    try {
        $doc = New-Object Windows.Data.Xml.Dom.XmlDocument
        $doc.LoadXml(('<toast><visual><binding template="ToastGeneric"><text>Extracting audio from {0} videos</text>' +
                '<progress value="{{value}}" valueStringOverride="{{count}}" status="{{file}}"/></binding></visual>' +
                '<audio silent="true"/></toast>') -f $Count)
        $t = New-Object Windows.UI.Notifications.ToastNotification $doc
        $t.Tag = $script:ToastTag
        $t.Group = $script:ToastGroup
        $t.Data = New-ProgressData 0 $Count $FirstName
        $script:Toasts.Show($t)
    }
    catch { }
}

function Update-Progress([int]$Done, [int]$Count, [string]$Name) {
    if (-not $script:Toasts) { return }
    try { [void]$script:Toasts.Update((New-ProgressData $Done $Count $Name), $script:ToastTag, $script:ToastGroup) } catch { }
}

function Clear-Progress {
    if (-not $script:Toasts) { return }
    try { [Windows.UI.Notifications.ToastNotificationManager]::History.Remove($script:ToastTag, $script:ToastGroup, $script:AppId) } catch { }
}

# Everything worked: a notification. Clicking it (or its button) shows $File in its folder.
function Show-Done([string]$Title, [string[]]$Lines, [string]$File) {
    $Lines = @($Lines | Where-Object { $_ })
    if ($script:Quiet) {
        Write-TestReport ((@("DONE: $Title") + $Lines + @("SHOW: $(Get-ShowLink $File)")) -join ' | ')
        return
    }
    if ($script:Toasts) {
        try {
            $canClick = Test-Path -LiteralPath "HKCU:\Software\Classes\$($script:ShowLink.TrimEnd(':'))"
            $link = ConvertTo-XmlText (Get-ShowLink $File)
            $texts = (@($Title) + $Lines | ForEach-Object { '<text>{0}</text>' -f (ConvertTo-XmlText $_) }) -join ''
            $xml = if ($canClick) {
                ('<toast activationType="protocol" launch="{0}"><visual><binding template="ToastGeneric">{1}</binding></visual>' +
                    '<actions><action content="Show in folder" activationType="protocol" arguments="{0}"/></actions></toast>') -f $link, $texts
            }
            else { '<toast><visual><binding template="ToastGeneric">{0}</binding></visual></toast>' -f $texts }
            $doc = New-Object Windows.Data.Xml.Dom.XmlDocument
            $doc.LoadXml($xml)
            $t = New-Object Windows.UI.Notifications.ToastNotification $doc
            $t.Tag = $script:ToastTag
            $t.Group = $script:ToastGroup
            $script:Toasts.Show($t)
            return
        }
        catch { }
    }
    # Not installed (run straight from the folder): a plain tray notification, nothing to click
    $text = $Lines -join "`n"
    if ($text.Length -gt 250) { $text = $text.Substring(0, 247) + '...' }   # Windows limit
    $n = New-Object System.Windows.Forms.NotifyIcon
    try {
        $n.Icon = [System.Drawing.SystemIcons]::Information
        $n.Visible = $true
        $n.ShowBalloonTip(4000, $Title, $text, [System.Windows.Forms.ToolTipIcon]::None)
        Start-Sleep -Seconds 6
    }
    finally {
        $n.Visible = $false
        $n.Dispose()
    }
}

# Something went wrong: Extract Audio's own dialog (no Windows message box, no error sound).
# $Rows: @{ Name; Reason; Detail }. $File: a saved file "Show in folder" can show, or $null.
function Show-Problem([string]$Title, [string]$Message, [object[]]$Rows, [string]$File) {
    $Rows = @($Rows)
    if ($script:Quiet) {
        $parts = @("ERROR: $Title")
        if ($Message) { $parts += $Message }
        $parts += $Rows | ForEach-Object { if ($_.Detail) { "$($_.Name): $($_.Reason) ($($_.Detail))" } else { "$($_.Name): $($_.Reason)" } }
        Write-TestReport ($parts -join ' | ')
        return
    }
    Clear-Progress
    try {
        Add-Type -Path (Join-Path $PSScriptRoot 'ExtractAudioDialog.cs') -ReferencedAssemblies System.Windows.Forms, System.Drawing
        $show = [ExtractAudio.ReportDialog]::ShowReport($Title, $Message,
            [string[]]@($Rows | ForEach-Object { $_.Name }), [string[]]@($Rows | ForEach-Object { $_.Reason }),
            [string[]]@($Rows | ForEach-Object { $_.Detail }), [bool]$File)
        if ($show) { Show-InFolder $File }
    }
    catch {
        # The dialog could not be loaded (a damaged install): say it in a notification instead
        $first = if ($Rows.Count) { "$($Rows[0].Name): $($Rows[0].Reason)" } else { $Message }
        Show-Done $Title @($first) $File
    }
}

# Splits an error into a plain reason (first line) and technical detail (the rest).
function Split-Problem([string]$Text) {
    $lines = @($Text -split "`r?`n", 2)
    $detail = if ($lines.Count -gt 1) { $lines[1].Trim() } else { '' }
    if ($detail.Length -gt 300) { $detail = $detail.Substring(0, 297) + '...' }
    return @($lines[0].Trim(), $detail)
}

# ---------- FFmpeg ----------

function Find-FFmpeg {
    $candidates = New-Object System.Collections.Generic.List[string]
    $candidates.Add((Join-Path $PSScriptRoot 'ffmpeg\ffmpeg.exe'))   # the slim build that ships with Extract Audio
    $candidates.Add((Join-Path $PSScriptRoot 'ffmpeg.exe'))          # copied in by hand (older installs)
    $cmd = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $candidates.Add($cmd.Source) }
    if ($env:LOCALAPPDATA) { $candidates.Add((Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\ffmpeg.exe')) }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return $c }
    }
    return $null
}

function ConvertTo-QuotedArg([string]$s) {
    return '"' + ($s -replace '"', '\"') + '"'
}

function Invoke-Tool([string]$Exe, [string[]]$ToolArgs) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = (($ToolArgs | ForEach-Object { ConvertTo-QuotedArg $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $p = [System.Diagnostics.Process]::Start($psi)
    $errTask = $p.StandardError.ReadToEndAsync()
    $out = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit()
    return [pscustomobject]@{ ExitCode = $p.ExitCode; Out = $out; Err = $errTask.Result }
}

# FFmpeg's last message, without the video's full path (the dialog already names the video)
function Get-LastLine([string]$Text, [string]$File = '') {
    $lines = @($Text -split "`r?`n" | Where-Object { $_.Trim() })
    if ($lines.Count -eq 0) { return '' }
    $line = $lines[-1].Trim()
    if ($File) { $line = $line.Replace("${File}: ", '') }
    return $line
}

# The sound format of the first audio track (the one '-map 0:a:0' takes), or $null if there is none.
# Read from FFmpeg's own description of the file, so no separate ffprobe is needed.
function Get-AudioCodec([string]$Ffmpeg, [string]$File) {
    $r = Invoke-Tool $Ffmpeg @('-hide_banner', '-nostdin', '-i', $File)
    # FFmpeg reports an error here because no output file is given; the description comes first.
    if ($r.Err -notmatch '(?m)^Input #0') {
        throw "Couldn't read this file. It may be damaged, or not a video.`n$(Get-LastLine $r.Err $File)"
    }
    $m = [regex]::Match($r.Err, '(?m)^\s*Stream #0:\d+.*?: Audio: ([A-Za-z0-9_]+)')
    if (-not $m.Success) { return $null }
    return $m.Groups[1].Value
}

# Claims a free output name by creating the (empty) file. Creating fails if the name is
# taken, even by another extraction running at the same moment, so a file is never shared
# or overwritten. Never overwrites: "name.m4a", then "name (1).m4a", "name (2).m4a", ...
function New-OutputFile([string]$Dir, [string]$Base, [string]$Ext) {
    for ($i = 0; $i -lt 1000; $i++) {
        $name = if ($i -eq 0) { "$Base.$Ext" } else { "$Base ($i).$Ext" }
        $candidate = Join-Path $Dir $name
        try {
            [System.IO.File]::Open($candidate, [System.IO.FileMode]::CreateNew,
                [System.IO.FileAccess]::Write, [System.IO.FileShare]::None).Dispose()
            return $candidate
        }
        catch {
            if (Test-Path -LiteralPath $candidate) { continue }   # taken: try the next number
            throw "Couldn't save a file in this folder.`n$Dir"
        }
    }
    throw "Couldn't find a free file name for $Base.$Ext.`n$Dir"
}

# Writes into a file this run created with New-OutputFile, so -y only replaces our own empty file.
function Convert-Audio([string]$Ffmpeg, [string]$InFile, [string]$OutFile, [string[]]$CodecArgs) {
    $a = @('-hide_banner', '-loglevel', 'error', '-nostdin', '-y',
        '-i', $InFile, '-map', '0:a:0', '-vn', '-sn', '-dn', '-map_metadata', '0') + $CodecArgs + @($OutFile)
    return Invoke-Tool $Ffmpeg $a
}

# Extracts the sound of one video. Returns @{ OutFile; Note }, or throws "Reason`nDetail".
function Export-Audio([string]$Ffmpeg, [string]$Video, [string]$Mode) {
    if (-not (Test-Path -LiteralPath $Video -PathType Leaf)) {
        throw "This file no longer exists.`n$Video"
    }
    $item = Get-Item -LiteralPath $Video
    $dir = $item.DirectoryName
    $base = [System.IO.Path]::GetFileNameWithoutExtension($item.Name)

    # Look at the audio track so we know what we are dealing with
    $codec = Get-AudioCodec $Ffmpeg $item.FullName
    if (-not $codec) {
        throw 'This video has no audio track.'
    }

    $wavOpts = @('-rf64', 'auto')               # WAVs over 4 GB stay readable
    $flacArgs = @('-c:a', 'flac')               # lossless, used when a straight copy is impossible
    $note = ''
    $canFallback = $false

    switch ($Mode) {
        'Mp3' {
            $ext = 'mp3'
            $codecArgs = @('-c:a', 'libmp3lame', '-b:a', '320k')
        }
        'Wav' {
            $ext = 'wav'
            $codecArgs = @('-c:a', 'pcm_s24le') + $wavOpts
        }
        default {
            $copyMap = @{
                aac = 'm4a'; alac = 'm4a'; mp3 = 'mp3'; mp2 = 'mp2'; opus = 'opus'; vorbis = 'ogg'
                flac = 'flac'; ac3 = 'ac3'; eac3 = 'eac3'; dts = 'dts'; truehd = 'thd'
                wmav1 = 'wma'; wmav2 = 'wma'; wmapro = 'wma'
            }
            $wavSafe = @('pcm_s16le', 'pcm_s24le', 'pcm_s32le', 'pcm_u8', 'pcm_f32le', 'pcm_f64le', 'pcm_alaw', 'pcm_mulaw')
            # Same sample depth, just the byte order WAV uses: lossless
            $toWav = @{
                pcm_s8 = 'pcm_s16le'; pcm_s16be = 'pcm_s16le'; pcm_s24be = 'pcm_s24le'
                pcm_s32be = 'pcm_s32le'; pcm_f32be = 'pcm_f32le'; pcm_f64be = 'pcm_f64le'
            }
            if ($wavSafe -contains $codec) {
                $ext = 'wav'; $codecArgs = @('-c:a', 'copy') + $wavOpts; $canFallback = $true
            }
            elseif ($toWav.ContainsKey($codec)) {
                $ext = 'wav'; $codecArgs = @('-c:a', $toWav[$codec]) + $wavOpts
            }
            elseif ($codec -like 'pcm_*') {
                $ext = 'wav'; $codecArgs = @('-c:a', 'pcm_s24le') + $wavOpts
            }
            elseif ($copyMap.ContainsKey($codec)) {
                $ext = $copyMap[$codec]; $codecArgs = @('-c:a', 'copy'); $canFallback = $true
            }
            else {
                $ext = 'flac'; $codecArgs = $flacArgs; $note = 'flac'
            }
        }
    }

    $outFile = New-OutputFile $dir $base $ext
    $result = Convert-Audio $Ffmpeg $item.FullName $outFile $codecArgs

    # If copying the stream did not work for this container, save it losslessly as FLAC
    if ($result.ExitCode -ne 0 -and $canFallback) {
        Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue   # our own file only
        $outFile = New-OutputFile $dir $base 'flac'
        $note = 'flac'
        $result = Convert-Audio $Ffmpeg $item.FullName $outFile $flacArgs
    }

    if ($result.ExitCode -ne 0) {
        Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue   # our own file only
        throw "FFmpeg couldn't extract the audio.`n$(Get-LastLine $result.Err $item.FullName)"
    }
    return [pscustomobject]@{ OutFile = $outFile; Note = $note }
}

# ---------- the batch ----------

$videos = New-Object System.Collections.Generic.List[string]
if ($ListFile) {
    try {
        Get-Content -LiteralPath $ListFile -Encoding UTF8 | Where-Object { $_.Trim() } | ForEach-Object { $videos.Add($_.Trim()) }
    }
    finally { Remove-Item -LiteralPath $ListFile -Force -ErrorAction SilentlyContinue }
}
foreach ($p in $Path) { if ($p) { $videos.Add($p) } }
if ($videos.Count -eq 0) { exit 1 }

$ffmpeg = Find-FFmpeg
if (-not $ffmpeg) {
    Show-Problem 'FFmpeg is missing' ("Extract Audio needs FFmpeg to work. Install Extract Audio again to put it back, " +
        'or install it with: winget install Gyan.FFmpeg') @() $null
    exit 1
}

$count = $videos.Count
$saved = New-Object System.Collections.Generic.List[object]
$failed = New-Object System.Collections.Generic.List[object]
if ($count -gt 1) { Start-Progress $count ([System.IO.Path]::GetFileName($videos[0])) }

for ($i = 0; $i -lt $count; $i++) {
    $video = $videos[$i]
    $name = [System.IO.Path]::GetFileName($video)
    if ($i -gt 0) { Update-Progress $i $count $name }
    try {
        $r = Export-Audio $ffmpeg $video $Mode
        $saved.Add([pscustomobject]@{ Video = $video; OutFile = $r.OutFile; Note = $r.Note })
        if ($script:Quiet -and $count -gt 1) { Write-TestReport "FILE OK: $video -> $($r.OutFile)" }
    }
    catch {
        $reason, $detail = Split-Problem $_.Exception.Message
        $failed.Add([pscustomobject]@{ Name = $name; Reason = $reason; Detail = $detail })
        if ($script:Quiet -and $count -gt 1) { Write-TestReport "FILE FAILED: $video -> $reason" }
    }
}

# ---------- one summary ----------

$firstSaved = if ($saved.Count) { $saved[0].OutFile } else { $null }
$flacCount = @($saved | Where-Object { $_.Note -eq 'flac' }).Count

if ($failed.Count -eq 0) {
    $names = @($saved | ForEach-Object { [System.IO.Path]::GetFileName($_.OutFile) })
    if ($count -eq 1) {
        $title = 'Audio extracted'
        $lines = @($names[0])
        if ($flacCount) { $lines += 'Saved as FLAC (lossless): this sound type cannot be copied untouched.' }
    }
    else {
        $title = "Audio extracted from $count videos"
        $list = if ($count -le 3) { $names -join ', ' } else { '{0}, {1} and {2} more' -f $names[0], $names[1], ($count - 2) }
        $lines = @($list)
        if ($flacCount) {
            $lines += if ($flacCount -eq 1) { '1 saved as FLAC (lossless): its sound type cannot be copied untouched.' }
            else { "$flacCount saved as FLAC (lossless): their sound type cannot be copied untouched." }
        }
    }
    try { Show-Done $title $lines $firstSaved } catch { }
    exit 0
}

if ($count -eq 1) {
    $title = "Couldn't extract the audio"
    $message = ''
}
elseif ($saved.Count -eq 0) {
    $title = "Couldn't extract the audio from $count videos"
    $message = ''
}
else {
    $title = "Couldn't extract the audio from $($failed.Count) of $count videos"
    $message = if ($saved.Count -eq 1) { 'The other one was saved next to its video.' }
    else { "The other $($saved.Count) were saved next to their videos." }
    if ($flacCount) { $message += " $flacCount saved as FLAC (lossless)." }
}
Show-Problem $title $message $failed.ToArray() $firstSaved
exit 1
