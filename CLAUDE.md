# Extract Audio

Windows Explorer right-click menu that saves a video's sound as its own file. PowerShell
scripts plus a tiny C# launcher, with a bundled slim FFmpeg. Details: `docs/DEVELOPING.md`.
Where the work stands: `PROJECT.md`.

- `ExtractAudio.ps1`: does the extraction, one video after another, one summary at the end.
- `ExtractAudioLauncher.cs`: compiled at install time; gathers all selected videos (Explorer starts
  one launcher per file) and starts the script once, without a window. `Show` handles the
  notification click.
- `ExtractAudioDialog.cs`: the app's own dialog (loaded with Add-Type only when needed). `icon.png`.
- `Install.ps1` / `Uninstall.ps1`: per-user install to `%LOCALAPPDATA%\ExtractAudioMenu`; registry
  work in `MenuRegistry.ps1` (the video-type list lives only in Install.ps1).
- `installer/ExtractAudio.nsi` + `InstallerArt.cs`: the setup program, built by
  `tools/build-installer.ps1` into `dist/ExtractAudio-Setup.exe` (same name every version: the
  README's download link depends on it). It runs `Install.ps1 -FromInstaller`.
- `ffmpeg/`: slim FFmpeg from `tools/build-ffmpeg.sh` (exe not in git).
- Version: `VERSION` (one place); `CHANGELOG.md` per release.

Rules that break things when missed:
- Test quietly: `tools\test.ps1` (`-Only <group>`; build the setup first for `installer`). It sets `EXTRACTAUDIO_TEST_QUIET=1`; never run
  `ExtractAudio.ps1` by hand without it, or a notification/message box pops up.
- Don't run `Install.ps1`/`Uninstall.ps1` to test: they change Ali's real registry and install.
- Output files must be claimed with `New-OutputFile` (CreateNew) before FFmpeg writes; only ever
  delete a file this run created.
- No Windows message box or `alert`-style popups: problems go to `ExtractAudioDialog.cs`.
- The launcher and dialog are C# 5 (the compiler that ships with Windows): no `$""` or `?.`.
- If a menu video type or a sound type is added, update `tools/build-ffmpeg.sh` lists and
  `tools/test.ps1` samples together.
