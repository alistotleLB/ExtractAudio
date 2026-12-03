# Changelog

## 1.0.0 (2026-12-03)

- Easy to install: one setup file (ExtractAudio-Setup.exe) installs Extract Audio just for you, with no administrator needed, and updates an older copy in place.
- Easy to remove: Extract Audio now appears in Windows' Installed apps, where you can uninstall it.
- First public release, on GitHub.

## 0.3.0 (2026-12-03)

- Select as many videos as you like: the menu no longer disappears when more than 15 are selected, and they are done one after another with one summary at the end.
- Progress while you wait: a batch shows a notification with a progress bar.
- Show in folder: click the "done" notification (or its button) to see the new audio file, even later from the notification centre. Notifications are now named "Extract Audio".
- Clearer problems: Extract Audio's own window lists any videos that didn't work and why, without the Windows error sound.
- General performance and stability improvements.

## 0.2.0 (2026-12-03)

- FFmpeg included: nothing extra to download or install.
- Safe to run twice: videos with the same name, or the same video picked twice, each get their own audio file. Before, one could silently replace the other.
- Original quality keeps its promise: when a sound can't be copied untouched, it is saved as lossless FLAC (not AAC), and the notification says so. AVCHD camera files (.mts, .m2ts) and .ts files are now copied untouched.
- General performance and stability improvements.

## 0.1.0 (2026-10-21)

- First version: right-click a video to save its sound as Original quality, MP3 or WAV.
