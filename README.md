<p align="center">
  <img src="icon.png" width="96" alt="Extract Audio icon">
</p>

<h1 align="center">Extract Audio</h1>

<p align="center"><b>Right-click a video. Get its sound as its own file.</b></p>

<p align="center">
  A small free tool for Windows that adds <b>Extract Audio</b> to the right-click menu of your videos.<br>
  Save the sound as MP3, as WAV for editing, or exactly as it is in the video. No editing software needed.
</p>

<p align="center">
  <a href="https://github.com/alistotleLB/ExtractAudio/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/alistotleLB/ExtractAudio?color=0B6B68&label=release"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-0B6B68"></a>
  <img alt="Windows 10 and 11" src="https://img.shields.io/badge/runs%20on-Windows%2010%20%7C%2011-444">
</p>

<p align="center">
  <a href="https://github.com/alistotleLB/ExtractAudio/releases/latest/download/ExtractAudio-Setup.exe"><img alt="Download Extract Audio for Windows" src="https://img.shields.io/badge/Download%20for%20Windows-ExtractAudio--Setup.exe%20(3%20MB)-0B6B68?style=for-the-badge&logo=windows&logoColor=white"></a>
</p>

## Download and install

1. Click the green **Download for Windows** button above. It downloads `ExtractAudio-Setup.exe` (about 3 MB).
2. Open the downloaded file. If Windows says **"Windows protected your PC"**, click **More info**, then **Run anyway**. (Extract Audio is free and not code-signed, so Windows doesn't recognise it yet.)
3. Click **Install**. It takes a few seconds, installs just for you, and doesn't ask for an administrator.
4. Click **Finish**. Your Videos folder opens so you can try it straight away.

<p align="center">
  <img src="docs/images/setup-finish.png" width="585" alt="The Extract Audio setup window saying 'Extract Audio is ready', with how to use it: right-click any video, choose Extract Audio, then MP3, WAV or Original quality">
</p>

## How to use it

1. Right-click any video in File Explorer. On Windows 11, click **Show more options** first (or press **Shift+F10**).
2. Point at **Extract Audio** and choose one of the three options below.
3. The sound is saved next to the video, with the same name. A notification says when it's done: click it, or its **Show in folder** button, to see the new file.

| Choose | You get | Good for |
|---|---|---|
| **Original quality (no re-encode)** | The sound exactly as it is in the video, instantly, with no quality loss (for example `.m4a`, `.mp3`, `.wav` or `.ac3`, whatever the video holds) | Keeping the best quality |
| **MP3 (320 kbps)** | An MP3 file | Sharing, phones, music players |
| **WAV (24-bit, for editing)** | A WAV file | Editing in Premiere, Resolve, Audition, Pro Tools |

You can select **many videos at once**. They are done one after another, with a progress notification and one summary at the end.

## What you can do with it

- **Pull the interview sound out of a rush** to send to a transcriber or a composer, without opening an editor.
- **Turn a whole folder of clips into WAVs** for a sound edit: select them all, right-click, WAV.
- **Keep a camera's sound untouched**: "Original quality" copies it as it is, so nothing is lost. If a sound can't be copied as it is, it is saved as lossless FLAC instead, and the notification tells you.
- **Never lose a file**: an existing file is never overwritten. If `interview.mp3` already exists, you get `interview (1).mp3`.

If something goes wrong, Extract Audio's own window lists the videos that didn't work and why. The others are still saved.

<p align="center">
  <img src="docs/images/problem-window.png" width="480" alt="Extract Audio's window saying 'Couldn't extract the audio from 1 of 6 videos. The other 5 were saved next to their videos.' It lists Timelapse clouds.mp4: This video has no audio track. Buttons: Show in folder, Close">
</p>

## Supported videos

`.mp4` `.mkv` `.mov` `.avi` `.wmv` `.flv` `.webm` `.m4v` `.mts` `.m2ts` `.mxf` `.ts` `.3gp` `.mpg` `.mpeg` `.vob`

Only the first sound track of a video is extracted.

## Requirements

- Windows 10 or Windows 11, 64-bit.
- Nothing else: FFmpeg, the free tool that does the actual work, is included.

## Questions

**I don't see Extract Audio when I right-click.**
On Windows 11 it is in the classic menu: click **Show more options** at the bottom of the menu, or press **Shift+F10**. Check that the file is one of the supported video types above.

**Where is the new file?**
In the same folder as the video, with the same name and a new ending (for example `Interview.mp4` gives `Interview.mp3`). Click the notification to open the folder with the file selected.

**Does it change my video?**
No. The video is only read, never changed.

**How do I remove it?**
Open Windows **Settings > Apps > Installed apps**, find **Extract Audio**, and choose **Uninstall**. Audio files you have already extracted are kept.

**How do I update it?**
Download the newest setup from the button above and run it. It replaces the old version in place.

## Known limitations

- Only the first sound track is extracted (videos with several languages or tracks give you the first one).
- The menu is in Windows 11's classic menu (Show more options), not the short one.
- Extract Audio doesn't update itself yet: download the newest version from this page.

## For developers

How it works, how to build the setup program and the bundled FFmpeg, and how to run the quiet test suite: [docs/DEVELOPING.md](docs/DEVELOPING.md).

## Licence and credits

Extract Audio is free and open source under the [MIT licence](LICENSE).

It includes a small build of [FFmpeg](https://ffmpeg.org) 9.1, licensed under the GNU LGPL 2.1 ([ffmpeg/COPYING.LGPLv2.1](ffmpeg/COPYING.LGPLv2.1)), with [LAME](https://lame.sourceforge.io) 4.0 and [mpg123](https://www.mpg123.de) 1.33.7 (both LGPL) and zlib. The exact build settings and where to get the source code are in [ffmpeg/BUILD-INFO.txt](ffmpeg/BUILD-INFO.txt); the build script is [tools/build-ffmpeg.sh](tools/build-ffmpeg.sh).

Created by Ali Chehade Farhat.
