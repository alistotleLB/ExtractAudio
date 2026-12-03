# Developing Extract Audio

## How it fits together

1. `Install.ps1` copies `ExtractAudio.ps1`, `VERSION` and the `ffmpeg` folder to
   `%LOCALAPPDATA%\ExtractAudioMenu`, compiles `ExtractAudioLauncher.cs` with the C#
   compiler that ships with Windows, and adds the menu under
   `HKCU\Software\Classes\SystemFileAssociations\<ext>\shell\ExtractAudio`.
2. Clicking a menu item runs `ExtractAudioLauncher.exe <Original|Mp3|Wav> "<file>"`, which
   starts `ExtractAudio.ps1` in a hidden PowerShell (no console window flashes).
3. `ExtractAudio.ps1` asks FFmpeg what sound the video has, claims a free output name by
   creating the file (so two runs at once never share a file), then lets FFmpeg write into it.

## The bundled FFmpeg

`ffmpeg/ffmpeg.exe` is a slim LGPL build (about 7 MB) made by `tools/build-ffmpeg.sh`, which
downloads the FFmpeg source, checks its signature, and switches on only the containers, sound
formats and encoders this tool uses. The exe is not stored in git; build it once:

1. Install MSYS2 (it lives in `C:\Users\USER\msys64`; delete the folder to remove it).
2. In the MSYS2 **UCRT64** shell, one-off:
   `pacman -S --needed make diffutils mingw-w64-ucrt-x86_64-gcc mingw-w64-ucrt-x86_64-nasm mingw-w64-ucrt-x86_64-lame mingw-w64-ucrt-x86_64-zlib`
3. From the project folder: `bash tools/build-ffmpeg.sh` (a few minutes).
   Another FFmpeg version: `FFMPEG_VERSION=9.2 bash tools/build-ffmpeg.sh`.

The result goes to `ffmpeg/` with `COPYING.LGPLv2.1` and `BUILD-INFO.txt`. If a new video or
sound type is added to the menu, add its demuxer/decoder to the lists in the build script and a
sample to `tools/test.ps1`.

## Tests (quiet: nothing pops up)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\test.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools\test.ps1 -Only clash
```

Groups: `formats`, `errors`, `names`, `clash`, `launcher`. The tests run the real
`ExtractAudio.ps1` with the bundled FFmpeg and set `EXTRACTAUDIO_TEST_QUIET=1`, which makes the
script print its messages instead of showing a notification or message box. The launcher test
also checks that no new window ever comes to the front. A full FFmpeg on PATH
(`winget install Gyan.FFmpeg`) is needed only to make the sample videos (kept in
`%TEMP%\ExtractAudioTests`) and to check results.

`Install.ps1` and `Uninstall.ps1` are not covered by the tests because they change the real
registry; try them by hand.
