<#
  Extract Audio
  Extracts the first audio track of a video file and saves it as a separate
  audio file in the same folder. Called from the Explorer right-click menu.

  Modes:
    Original - copy the audio stream as-is (no re-encode, no quality loss, very fast).
               If that is impossible, it is saved as lossless FLAC and the notification says so.
    Mp3      - encode to MP3, 320 kbps
    Wav      - encode to 24-bit PCM WAV (handy for editing)

  Tests set EXTRACTAUDIO_TEST_QUIET=1: messages are then printed instead of shown,
  so nothing pops up while testing.
#>
param(
    [Parameter(Mandatory = $true)][string]$Path,
    [ValidateSet('Original', 'Mp3', 'Wav')][string]$Mode = 'Original'
)

$ErrorActionPreference = 'Stop'
$script:Quiet = ($env:EXTRACTAUDIO_TEST_QUIET -eq '1')
if (-not $script:Quiet) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
}

$script:OutFile = $null

function Show-Error([string]$Message) {
    if ($script:Quiet) { Write-Output "ERROR: $Message"; return }
    [void][System.Windows.Forms.MessageBox]::Show($Message, 'Extract Audio',
        [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
}

function Show-Toast([string]$Title, [string]$Text) {
    if ($script:Quiet) { Write-Output "DONE: $Title | $($Text -replace "`n", ' | ')"; return }
    if ($Text.Length -gt 250) { $Text = $Text.Substring(0, 247) + '...' }   # Windows limit
    $n = New-Object System.Windows.Forms.NotifyIcon
    try {
        $n.Icon = [System.Drawing.SystemIcons]::Information
        $n.Visible = $true
        # Clicking the notification reveals the new file in Explorer
        $n.add_BalloonTipClicked({
            if ($script:OutFile) {
                Start-Process explorer.exe -ArgumentList ('/select,"{0}"' -f $script:OutFile)
            }
        })
        $n.ShowBalloonTip(4000, $Title, $Text, [System.Windows.Forms.ToolTipIcon]::Info)
        $end = (Get-Date).AddSeconds(6)
        while ((Get-Date) -lt $end) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 100
        }
    }
    finally {
        $n.Visible = $false
        $n.Dispose()
    }
}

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

function Get-LastLine([string]$Text) {
    $lines = @($Text -split "`r?`n" | Where-Object { $_.Trim() })
    if ($lines.Count -eq 0) { return '' }
    return $lines[-1].Trim()
}

# The sound format of the first audio track (the one '-map 0:a:0' takes), or $null if there is none.
# Read from FFmpeg's own description of the file, so no separate ffprobe is needed.
function Get-AudioCodec([string]$Ffmpeg, [string]$File) {
    $r = Invoke-Tool $Ffmpeg @('-hide_banner', '-nostdin', '-i', $File)
    # FFmpeg reports an error here because no output file is given; the description comes first.
    if ($r.Err -notmatch '(?m)^Input #0') {
        throw "Could not read this file:`n$(Get-LastLine $r.Err)"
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
            throw "Could not save a file in this folder:`n$Dir"
        }
    }
    throw "Could not find a free file name for $Base.$Ext in:`n$Dir"
}

# Writes into a file this run created with New-OutputFile, so -y only replaces our own empty file.
function Convert-Audio([string]$Ffmpeg, [string]$InFile, [string]$OutFile, [string[]]$CodecArgs) {
    $a = @('-hide_banner', '-loglevel', 'error', '-nostdin', '-y',
        '-i', $InFile, '-map', '0:a:0', '-vn', '-sn', '-dn', '-map_metadata', '0') + $CodecArgs + @($OutFile)
    return Invoke-Tool $Ffmpeg $a
}

try {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "File not found:`n$Path"
    }

    $ffmpeg = Find-FFmpeg
    if (-not $ffmpeg) {
        throw ("FFmpeg was not found. Please run Install.cmd again.`n`n" +
            "Or install it with:`n    winget install Gyan.FFmpeg")
    }

    $item = Get-Item -LiteralPath $Path
    $dir = $item.DirectoryName
    $base = [System.IO.Path]::GetFileNameWithoutExtension($item.Name)

    # Look at the audio track so we know what we are dealing with
    $codec = Get-AudioCodec $ffmpeg $item.FullName
    if (-not $codec) {
        throw "This video has no audio track:`n$($item.Name)"
    }

    $wavOpts = @('-rf64', 'auto')               # WAVs over 4 GB stay readable
    $flacArgs = @('-c:a', 'flac')               # lossless, used when a straight copy is impossible
    $flacNote = 'Saved as FLAC (lossless): this sound type cannot be copied untouched.'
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
                $ext = 'flac'; $codecArgs = $flacArgs; $note = $flacNote
            }
        }
    }

    $outFile = New-OutputFile $dir $base $ext
    $result = Convert-Audio $ffmpeg $item.FullName $outFile $codecArgs

    # If copying the stream did not work for this container, save it losslessly as FLAC
    if ($result.ExitCode -ne 0 -and $canFallback) {
        Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue
        $outFile = New-OutputFile $dir $base 'flac'
        $note = $flacNote
        $result = Convert-Audio $ffmpeg $item.FullName $outFile $flacArgs
    }

    if ($result.ExitCode -ne 0) {
        Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue   # our own file only
        throw "FFmpeg could not extract the audio:`n$($result.Err.Trim())"
    }

    $script:OutFile = $outFile
    $text = [System.IO.Path]::GetFileName($outFile)
    if ($note) { $text += "`n$note" }
    try {
        Show-Toast 'Audio extracted' "$text`nClick to show in folder"
    }
    catch { }
}
catch {
    Show-Error $_.Exception.Message
    exit 1
}
