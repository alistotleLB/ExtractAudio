# Developing Extract Audio

## How it fits together

1. `Install.ps1` copies `ExtractAudio.ps1`, `ExtractAudioDialog.cs`, `icon.png`, `VERSION` and
   the `ffmpeg` folder to `%LOCALAPPDATA%\ExtractAudioMenu`, compiles `ExtractAudioLauncher.cs`
   with the C# compiler that ships with Windows, and (through `MenuRegistry.ps1`) adds the menu
   under `HKCU\Software\Classes\SystemFileAssociations\<ext>\shell\ExtractAudio`, the
   notification name under `...\Classes\AppUserModelId\ExtractAudio` and the
   `extractaudio-show:` link under `...\Classes\extractaudio-show`. It first removes the menu
   from every type (`Remove-ExtractAudioRegistry`), so a type dropped from `$Extensions` is
   cleaned up; Uninstall uses the same function and has no list of its own.
2. The menu has `MultiSelectModel=Player` on the menu key and on each item. Without it Windows
   hides the menu when more than 15 files are selected. Explorer still runs the command once
   per selected file, all at once.
3. Each `ExtractAudioLauncher.exe <Original|Mp3|Wav> "<file>"` tries to become the gatherer
   (a named mutex per session, option and install folder). The gatherer receives the other
   launchers' files through a named pipe until none has arrived for 0.8 s, sorts them as
   Explorer does, writes them to a list file in %TEMP% and starts `ExtractAudio.ps1 -ListFile`
   in a hidden PowerShell (no console window flashes). The others exit once the gatherer
   confirms it has their file.
4. `ExtractAudio.ps1` does the videos one after another. For each it asks FFmpeg what sound
   the video has, claims a free output name by creating the file (so two runs at once never
   share a file), then lets FFmpeg write into it. A batch shows a silent notification with a
   progress bar; the end shows one summary: a notification if everything worked (clicking it
   or "Show in folder" opens `extractaudio-show:<file>`, which runs `ExtractAudioLauncher.exe
   Show`, which only opens Explorer on that file), or the dialog in `ExtractAudioDialog.cs`
   (loaded with Add-Type only when needed) listing what went wrong.
5. Run straight from the folder (not installed), notifications fall back to a plain tray
   balloon with nothing to click.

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

Groups: `formats`, `errors`, `names`, `clash`, `batch`, `launcher`, `registry`, `dialog`. The
tests run the real `ExtractAudio.ps1` with the bundled FFmpeg and set
`EXTRACTAUDIO_TEST_QUIET=1`, which makes the script print its messages (and add them to the file
named by `EXTRACTAUDIO_TEST_LOG`, if set) instead of showing a notification or dialog. The
launcher test starts 20 launchers at once, as Explorer does, checks they make one batch with one
summary, that no new window ever comes to the front, and that the notification's link reaches
`Show` (which, with `EXTRACTAUDIO_TEST_LOG` set, writes what it would open instead of opening
Explorer). The registry test works only under `HKCU\Software\ExtractAudioTests`. The dialog
test draws the dialog into PNGs in `%TEMP%\ExtractAudioTests\dialog` without showing it: look
at them after changing the dialog. A full FFmpeg on PATH
(`winget install Gyan.FFmpeg`) is needed only to make the sample videos (kept in
`%TEMP%\ExtractAudioTests`) and to check results.

`Install.ps1` and `Uninstall.ps1` themselves are not run by the tests because they change the
real registry; their registry logic is tested through `MenuRegistry.ps1`. Try them by hand.

`icon.png` is drawn by the dialog code; to redraw it:
`Add-Type -Path ExtractAudioDialog.cs -ReferencedAssemblies System.Windows.Forms, System.Drawing; [ExtractAudio.ReportDialog]::SaveIconPng("$PWD\icon.png", 256)`
