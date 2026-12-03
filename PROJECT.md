# Extract Audio: where things stand

Version 0.2.0 (2026-12-03). Not on GitHub; local git only.

## Done
- 2026-12-03 technical audit; git set up (first commit = the files as found).
- Slim FFmpeg 9.1 (7.3 MB, LGPL) built with MSYS2 and bundled; ffprobe and winget no longer needed.
- Audit findings fixed: 1 (two runs at once shared/overwrote a file), 2 ("Original quality"
  re-encoded to AAC; .ts/.mts/.m2ts were always re-encoded), 3 (installer said "FFmpeg found"
  for a copy the menu couldn't use). Small fixes: WAV over 4 GB (`-rf64 auto`), big-endian
  32-bit/float PCM kept at full depth.
- Quiet test suite `tools/test.ps1`: 296 checks pass.

## Still open (from the audit)
4. Video-type list lives in both Install.ps1 and Uninstall.ps1; changing it leaves broken menu
   entries. Fix: both scripts remove every `...\shell\ExtractAudio` key.
5. More than 15 videos selected: menu may vanish (unconfirmed); 15 or fewer run all at once.
   Fix: one launcher for all selected files, processed one after another, one summary.
6. Errors use the Windows system message box (against the branded-popups rule); notification
   shows as "Windows PowerShell" and clicking it after 6 s does nothing.
- Small: uninstall reports success even if files were in use.
- Not tested automatically: Install.ps1 / Uninstall.ps1 (real registry), the copy-failed-so-FLAC
  fallback path (hard to trigger), the visible notification and error box.

## Next
- Run Install.cmd by hand once to update the installed copy (the installed one is still 0.1.0).
