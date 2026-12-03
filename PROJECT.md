# Extract Audio: where things stand

Version 0.3.0 (2026-12-03). Not on GitHub; local git only.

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
  launcher, registry, dialog).

## Design direction
Extract Audio's own windows: familiar Windows dialog shape (title bar, grey footer with buttons
on the right), Segoe UI Variable (ships with Windows 11; falls back to Segoe UI), one deep-teal
accent (#0B6B68 light, #4CC2B8 dark) for the primary button and the mark, light or dark following
Windows. Signature: the level-meter mark (five bars), also the notification icon (`icon.png`).

## Still open
- Not tested automatically: Install.ps1 / Uninstall.ps1 against the real registry, the
  copy-failed-so-FLAC fallback path (hard to trigger), the visible notification and the dialog
  on screen (the dialog is drawn to images by the tests; the notification was checked silently).
- After installing 0.3.0, try once by hand: select 20+ videos, use the menu, click the
  notification; and one video with no sound, to see the dialog.

## Next
- Run Install.cmd by hand once to update the installed copy (the installed one is still 0.1.0).
