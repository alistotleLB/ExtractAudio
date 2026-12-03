<#
  Extract Audio
  Extracts the first audio track of a video file and saves it as a separate
  audio file in the same folder. Called from the Explorer right-click menu.

  Modes:
    Original - copy the audio stream as-is (no re-encode, no quality loss, very fast)
    Mp3      - encode to MP3, 320 kbps
    Wav      - encode to 24-bit PCM WAV (handy for editing)
#>
param(
    [Parameter(Mandatory = $true)][string]$Path,
    [ValidateSet('Original', 'Mp3', 'Wav')][string]$Mode = 'Original'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:OutFile = $null

function Show-Error([string]$Message) {
    [void][System.Windows.Forms.MessageBox]::Show($Message, 'Extract Audio',
        [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
}

function Show-Toast([string]$Title, [string]$Text) {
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

function Find-Tool([string]$Name) {
    $exe = "$Name.exe"
    $candidates = New-Object System.Collections.Generic.List[string]
    $candidates.Add((Join-Path $PSScriptRoot $exe))
    $cmd = Get-Command $exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $candidates.Add($cmd.Source) }
    if ($env:LOCALAPPDATA) { $candidates.Add((Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links\$exe")) }
    $candidates.Add("C:\ffmpeg\bin\$exe")
    $candidates.Add("C:\Program Files\ffmpeg\bin\$exe")
    $candidates.Add("C:\ProgramData\chocolatey\bin\$exe")
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return $c }
    }
    # winget installs the full package under here; the Links shim may not be visible yet
    if ($env:LOCALAPPDATA) {
        $pkgs = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
        if (Test-Path -LiteralPath $pkgs) {
            $f = Get-ChildItem -LiteralPath $pkgs -Recurse -Filter $exe -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($f) { return $f.FullName }
        }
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

function Convert-Audio([string]$Ffmpeg, [string]$InFile, [string]$OutFile, [string[]]$CodecArgs) {
    $a = @('-hide_banner', '-loglevel', 'error', '-nostdin', '-n',
        '-i', $InFile, '-map', '0:a:0', '-vn', '-sn', '-dn', '-map_metadata', '0') + $CodecArgs + @($OutFile)
    return Invoke-Tool $Ffmpeg $a
}

try {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "File not found:`n$Path"
    }

    $ffmpeg = Find-Tool 'ffmpeg'
    if (-not $ffmpeg) {
        throw ("FFmpeg was not found.`n`nInstall it with:`n    winget install Gyan.FFmpeg`n`n" +
            "or place ffmpeg.exe and ffprobe.exe in:`n$PSScriptRoot")
    }
    $ffprobe = Find-Tool 'ffprobe'

    $item = Get-Item -LiteralPath $Path
    $dir = $item.DirectoryName
    $base = [System.IO.Path]::GetFileNameWithoutExtension($item.Name)

    # Look at the audio track so we know what we are dealing with
    $codec = ''
    if ($ffprobe) {
        $probe = Invoke-Tool $ffprobe @('-v', 'error', '-select_streams', 'a:0',
            '-show_entries', 'stream=codec_name', '-of', 'default=noprint_wrappers=1:nokey=1', $item.FullName)
        if ($probe.ExitCode -ne 0) {
            throw "Could not read this file:`n$($probe.Err.Trim())"
        }
        $codec = $probe.Out.Trim()
        if (-not $codec) {
            throw "This video has no audio track:`n$($item.Name)"
        }
    }

    $aacFallback = @('-c:a', 'aac', '-b:a', '256k')
    $fallbackExt = 'm4a'
    $canFallback = $false

    switch ($Mode) {
        'Mp3' {
            $ext = 'mp3'
            $codecArgs = @('-c:a', 'libmp3lame', '-b:a', '320k')
        }
        'Wav' {
            $ext = 'wav'
            $codecArgs = @('-c:a', 'pcm_s24le')
        }
        default {
            $copyMap = @{
                aac = 'm4a'; alac = 'm4a'; mp3 = 'mp3'; mp2 = 'mp2'; opus = 'opus'; vorbis = 'ogg'
                flac = 'flac'; ac3 = 'ac3'; eac3 = 'eac3'; dts = 'dts'; truehd = 'thd'
                wmav1 = 'wma'; wmav2 = 'wma'; wmapro = 'wma'
            }
            $wavSafe = @('pcm_s16le', 'pcm_s24le', 'pcm_s32le', 'pcm_u8', 'pcm_f32le', 'pcm_f64le', 'pcm_alaw', 'pcm_mulaw')
            if ($wavSafe -contains $codec) {
                $ext = 'wav'; $codecArgs = @('-c:a', 'copy'); $canFallback = $true
            }
            elseif ($codec -like 'pcm_*') {
                $ext = 'wav'; $codecArgs = @('-c:a', 'pcm_s24le')
            }
            elseif ($copyMap.ContainsKey($codec)) {
                $ext = $copyMap[$codec]; $codecArgs = @('-c:a', 'copy'); $canFallback = $true
            }
            else {
                $ext = $fallbackExt; $codecArgs = $aacFallback
            }
        }
    }

    # Never overwrite an existing file: add (1), (2), ... if needed
    function Get-FreeName([string]$Dir, [string]$Base, [string]$Ext) {
        $candidate = Join-Path $Dir "${Base}.${Ext}"
        $i = 1
        while (Test-Path -LiteralPath $candidate) {
            $candidate = Join-Path $Dir "${Base} (${i}).${Ext}"
            $i++
        }
        return $candidate
    }

    $outFile = Get-FreeName $dir $base $ext
    $result = Convert-Audio $ffmpeg $item.FullName $outFile $codecArgs

    # If copying the stream did not work for this container, fall back to AAC
    if ($result.ExitCode -ne 0 -and $canFallback) {
        if (Test-Path -LiteralPath $outFile) { Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue }
        $ext = $fallbackExt
        $outFile = Get-FreeName $dir $base $ext
        $result = Convert-Audio $ffmpeg $item.FullName $outFile $aacFallback
    }

    if ($result.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $outFile) { Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue }
        throw "FFmpeg could not extract the audio:`n$($result.Err.Trim())"
    }

    $script:OutFile = $outFile
    try {
        Show-Toast 'Audio extracted' ("{0}`nClick to show in folder" -f [System.IO.Path]::GetFileName($outFile))
    }
    catch { }
}
catch {
    Show-Error $_.Exception.Message
    exit 1
}
