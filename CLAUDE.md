# Extract Audio

Windows Explorer right-click menu that saves a video's sound as its own file. PowerShell
scripts plus a tiny C# launcher, with a bundled slim FFmpeg. Details: `docs/DEVELOPING.md`.
Where the work stands: `PROJECT.md`.

- `ExtractAudio.ps1`: does the extraction (the only file that runs on each click).
- `Install.ps1` / `Uninstall.ps1`: per-user install to `%LOCALAPPDATA%\ExtractAudioMenu` + HKCU menu keys.
- `ExtractAudioLauncher.cs`: compiled at install time; starts the script without a window.
- `ffmpeg/`: slim FFmpeg from `tools/build-ffmpeg.sh` (exe not in git).
- Version: `VERSION` (one place); `CHANGELOG.md` per release.

Rules that break things when missed:
- Test quietly: `tools\test.ps1` (`-Only <group>`). It sets `EXTRACTAUDIO_TEST_QUIET=1`; never run
  `ExtractAudio.ps1` by hand without it, or a notification/message box pops up.
- Don't run `Install.ps1`/`Uninstall.ps1` to test: they change Ali's real registry and install.
- Output files must be claimed with `New-OutputFile` (CreateNew) before FFmpeg writes; only ever
  delete a file this run created.
- If a menu video type or a sound type is added, update `tools/build-ffmpeg.sh` lists and
  `tools/test.ps1` samples together.
