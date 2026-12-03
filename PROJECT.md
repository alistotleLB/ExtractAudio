# Extract Audio: where things stand

Version 1.0.0 (2026-12-04). Public on GitHub: https://github.com/alistotleLB/ExtractAudio

## Done
- 2026-12-03 technical audit; git set up (first commit = the files as found).
- Slim FFmpeg 9.1 (7.3 MB, LGPL) built with MSYS2 and bundled; ffprobe and winget no longer needed.
- Audit findings fixed: 1 (two runs at once shared/overwrote a file), 2 ("Original quality"
  re-encoded to AAC; .ts/.mts/.m2ts were always re-encoded), 3 (installer said "FFmpeg found"
  for a copy the menu couldn't use). Small fixes: WAV over 4 GB (`-rf64 auto`), big-endian
  32-bit/float PCM kept at full depth.
- 0.3.0: the rest of the audit (findings 4-6).
  - 4: `MenuRegistry.ps1` (shared by Install/Uninstall) removes every
    `SystemFileAssociations\*\shell\ExtractAudio` key, so the video-type list lives only in
    Install.ps1. Uninstall now says which files it couldn't remove (in use).
  - 5: confirmed on 2026-12-03 with a throwaway `.eatestvid` type: with 16+ files selected the
    menu vanished (15 showed it). Now `MultiSelectModel=Player` on the menu and its items.
    Explorer still starts one launcher per file (20 files = 20 launchers), so the first launcher
    gathers the rest through a named pipe and runs the script once: one after another, a
    progress notification, one summary.
  - 6: `ExtractAudioDialog.cs`, the app's own dialog (no message box, no error sound).
    Notifications are real Windows notifications named "Extract Audio" with the app icon;
    clicking one (or "Show in folder") opens an `extractaudio-show:` link the launcher handles.
    Checked on 2026-12-03 that a registered name delivers, updates and clears a notification
    (silently, with a throwaway name).
- Quiet test suite `tools/test.ps1`: all groups pass (formats, errors, names, clash, batch,
  launcher, registry, dialog, installer).
- 1.0.0: setup program `ExtractAudio-Setup.exe` (NSIS from MSYS2, `installer/ExtractAudio.nsi`,
  built by `tools/build-installer.ps1`): per-user, branded (teal sidebar from the app's mark,
  white pages, own words, Install button on the welcome page, "Open my Videos folder to try
  it"), Installed apps entry with its own uninstaller. Quiet `installer` test group installs,
  updates, extracts and uninstalls on a test folder and test registry key. README.md, LICENSE
  (MIT), docs/releases/1.0.0.md. README.txt removed (README.md replaces it).
- 2026-12-04: 1.0.0 installed for real on Ali's PC (replaced 0.1.0); the setup's welcome and
  finish pages were checked on screen, and Ali's own right-click run worked (an MP3, then 6 videos
  to WAV: 5 WAVs saved, the clip with no sound skipped).

## Design direction
Extract Audio's own windows: familiar Windows dialog shape (title bar, grey footer with buttons
on the right), Segoe UI Variable (ships with Windows 11; falls back to Segoe UI), one deep-teal
accent (#0B6B68 light, #4CC2B8 dark) for the primary button and the mark, light or dark following
Windows. Signature: the level-meter mark (five bars), also the notification icon (`icon.png`).

## Still open
- README has no screenshot of the right-click menu or the notification (Ali skipped them on
  2026-12-04). To add: in a sample folder, the classic menu open on a video with the Extract
  Audio submenu showing; the "Audio extracted" notification; save to docs/images/.
- Not code-signed: SmartScreen warns on first run (README explains More info > Run anyway).
- No self-update or About window yet (Ali chose installer + GitHub only for 1.0.0); his
  standing rules want visible updates, About, What's new and a first-run tour.
- Not tested automatically: Install.cmd / Uninstall.cmd against the real registry, the
  copy-failed-so-FLAC fallback path (hard to trigger).

## Next
- Decide on About / update check / What's new for a 1.1.0.
