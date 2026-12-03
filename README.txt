EXTRACT AUDIO - right-click menu for Windows
=============================================
(The version number is in the VERSION file and is shown when you install.)

What it does
------------
Right-click a video file > Extract Audio > pick a format. The audio is saved
as a separate file in the same folder, with the same name as the video.
A notification appears when it is done: click it, or its "Show in folder"
button, to see the new file. If something goes wrong, a small Extract Audio
window lists the videos that didn't work and why.

  Original quality  Copies the audio untouched. Instant, no quality loss.
                    File type follows the source (AAC -> .m4a, MP3 -> .mp3,
                    PCM -> .wav, AC3 -> .ac3, etc.). If a sound type can't be
                    copied as it is, it is saved as lossless FLAC instead and
                    the notification tells you.
  MP3               Encodes to MP3, 320 kbps.
  WAV               Encodes to 24-bit WAV, good for editing.

Install
-------
1. Unzip this folder anywhere.
2. Double-click Install.cmd.
   - No admin rights needed; it installs for your user only.
   - Nothing else to download: FFmpeg, the tool that does the work, is included.
3. Right-click any video. On Windows 11 click "Show more options"
   (or press Shift+F10) to see the classic menu where it lives.

Uninstall
---------
Double-click Uninstall.cmd. An FFmpeg you installed separately is not removed.

Notes
-----
- Only the first audio track is extracted.
- An existing file is never overwritten; you get "name (1).m4a" instead.
- Select as many videos as you like: they are done one after another, with a
  progress notification and one summary at the end. Videos with the same name
  (interview.mp4 and interview.mov) each get their own file.
- Supported: mp4 mkv mov avi wmv flv webm m4v mts m2ts mxf ts 3gp mpg mpeg vob.
  Edit the $Extensions list at the top of Install.ps1 to change that, then
  run Install.cmd again.
- Files are installed to %LOCALAPPDATA%\ExtractAudioMenu.

Licence of the included FFmpeg
------------------------------
The ffmpeg folder holds a small build of FFmpeg (https://ffmpeg.org) under the
GNU LGPL v2.1 (see ffmpeg\COPYING.LGPLv2.1). It includes LAME and mpg123
(LGPL) and zlib. How it was built and where its source code is:
ffmpeg\BUILD-INFO.txt.

Created by Ali Chehade Farhat
