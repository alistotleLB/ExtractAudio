; Extract Audio's setup program. Built by tools\build-installer.ps1, which passes:
;   VERSION  e.g. 1.0.0        STAGE  folder with the files to install
;   ART      icon / sidebar / header drawn by InstallerArt.cs        OUTFILE  the setup .exe
;
; Installs for the current user only (no administrator), into %LOCALAPPDATA%\ExtractAudioMenu,
; the same folder Install.cmd used, so it updates an older copy in place. The menu itself is
; registered by Install.ps1 -FromInstaller (one place for the video-type list) and removed by
; Uninstall.ps1 -KeepFiles. Silent: /S (and /D=<folder> to pick the folder).
;
; Tests only: if EXTRACTAUDIO_TEST_REGROOT starts with Software\ExtractAudioTests\, the
; "Installed apps" entry also goes under Software\ExtractAudioTests (MenuRegistry.ps1 moves the
; menu the same way), so tools\test.ps1 can install and uninstall without touching the real ones.

Unicode true
Target amd64-unicode
ManifestDPIAware true
RequestExecutionLevel user
SetCompressor /SOLID lzma

!define APP "Extract Audio"
!define PUBLISHER "Ali Chehade Farhat"
!define REPO "https://github.com/alistotleLB/ExtractAudio"
!define UNINST_EXE "Uninstall Extract Audio.exe"
!define REAL_UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\ExtractAudio"
!define TEST_UNINST_KEY "Software\ExtractAudioTests\Uninstall\ExtractAudio"

Name "${APP}"
Caption "${APP} ${VERSION} setup"
UninstallCaption "Remove ${APP}"
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\ExtractAudioMenu"
BrandingText "${APP} ${VERSION}"
ShowInstDetails nevershow
ShowUninstDetails nevershow
SetFont "Segoe UI" 9

VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${APP}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "FileDescription" "${APP} setup"
VIAddVersionKey "CompanyName" "${PUBLISHER}"
VIAddVersionKey "LegalCopyright" "Created by ${PUBLISHER}"

!include "MUI2.nsh"
!include "LogicLib.nsh"

; ---------- look: white pages like the app's light theme, deep-teal sidebar art ----------
!define MUI_ICON "${ART}\icon.ico"
!define MUI_UNICON "${ART}\icon.ico"
!define MUI_BGCOLOR "FFFFFF"
!define MUI_TEXTCOLOR "1A1A1A"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${ART}\sidebar.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "${ART}\sidebar.bmp"
!define MUI_WELCOMEFINISHPAGE_BITMAP_STRETCH "FitControl"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP_STRETCH "FitControl"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "${ART}\header.bmp"
!define MUI_HEADERIMAGE_UNBITMAP "${ART}\header.bmp"
!define MUI_HEADERIMAGE_BITMAP_STRETCH "FitControl"
!define MUI_HEADERIMAGE_UNBITMAP_STRETCH "FitControl"
!define MUI_INSTFILESPAGE_PROGRESSBAR "smooth"
!define MUI_ABORTWARNING
!define MUI_ABORTWARNING_TEXT "Stop installing ${APP}?"

; ---------- install pages ----------
!define MUI_WELCOMEPAGE_TITLE "Welcome to ${APP}"
!define MUI_WELCOMEPAGE_TEXT "Extract Audio adds a menu to your videos: right-click one and save its sound as its own file, as MP3, WAV, or the original sound untouched.$\r$\n$\r$\nIt installs just for you, needs no administrator, and includes everything it needs.$\r$\n$\r$\nClick Install to begin. It takes a few seconds."
!define MUI_PAGE_CUSTOMFUNCTION_SHOW WelcomeShow
!insertmacro MUI_PAGE_WELCOME

!define MUI_PAGE_HEADER_TEXT "Installing ${APP}"
!define MUI_PAGE_HEADER_SUBTEXT "This takes a few seconds."
!define MUI_INSTFILESPAGE_FINISHHEADER_TEXT "${APP} is installed"
!define MUI_INSTFILESPAGE_FINISHHEADER_SUBTEXT ""
!define MUI_INSTFILESPAGE_ABORTHEADER_TEXT "${APP} was not installed"
!define MUI_INSTFILESPAGE_ABORTHEADER_SUBTEXT "Show details explains why."
!insertmacro MUI_PAGE_INSTFILES

!define MUI_FINISHPAGE_TITLE "${APP} is ready"
!define MUI_FINISHPAGE_TEXT "Right-click any video and choose Extract Audio, then MP3, WAV or Original quality. The sound is saved next to the video.$\r$\n$\r$\nOn Windows 11, click Show more options first (or press Shift+F10)."
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_TEXT "Open my Videos folder to try it"
!define MUI_FINISHPAGE_RUN_FUNCTION OpenVideos
!define MUI_FINISHPAGE_LINK "Extract Audio on GitHub"
!define MUI_FINISHPAGE_LINK_LOCATION "${REPO}"
!define MUI_FINISHPAGE_LINK_COLOR "0B6B68"
!insertmacro MUI_PAGE_FINISH

; ---------- uninstall pages ----------
!define MUI_WELCOMEPAGE_TITLE "Remove ${APP}"
!define MUI_WELCOMEPAGE_TEXT "This removes the Extract Audio menu from your videos, and the app's files, including its own copy of FFmpeg.$\r$\n$\r$\nAudio files you have already extracted are kept.$\r$\n$\r$\nClick Remove to continue."
!define MUI_PAGE_CUSTOMFUNCTION_SHOW un.WelcomeShow
!insertmacro MUI_UNPAGE_WELCOME

!define MUI_PAGE_HEADER_TEXT "Removing ${APP}"
!define MUI_PAGE_HEADER_SUBTEXT ""
!define MUI_INSTFILESPAGE_FINISHHEADER_TEXT "${APP} was removed"
!define MUI_INSTFILESPAGE_FINISHHEADER_SUBTEXT ""
!define MUI_UNFINISHPAGE_NOAUTOCLOSE
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"

Var UninstKey
Var PowerShell

; The "Next" button on the welcome page says what it does.
Function WelcomeShow
  GetDlgItem $0 $HWNDPARENT 1
  SendMessage $0 ${WM_SETTEXT} 0 "STR:&Install"
FunctionEnd
Function un.WelcomeShow
  GetDlgItem $0 $HWNDPARENT 1
  SendMessage $0 ${WM_SETTEXT} 0 "STR:&Remove"
FunctionEnd

Function OpenVideos
  ExecShell "open" "$VIDEOS"
FunctionEnd

!macro Setup
  StrCpy $UninstKey "${REAL_UNINST_KEY}"
  ReadEnvStr $0 EXTRACTAUDIO_TEST_REGROOT
  StrCpy $1 $0 27
  ${If} $1 == "Software\ExtractAudioTests\"
    StrCpy $UninstKey "${TEST_UNINST_KEY}"
  ${EndIf}
  StrCpy $PowerShell "$SYSDIR\WindowsPowerShell\v1.0\powershell.exe"
!macroend
Function .onInit
  !insertmacro Setup
FunctionEnd
Function un.onInit
  !insertmacro Setup
FunctionEnd

; ---------- install ----------
Section "Install"
  SetOutPath "$INSTDIR"
  ; An older copy from Install.cmd built its launcher from this file; the setup brings a ready one.
  Delete "$INSTDIR\ExtractAudioLauncher.cs"

  ; If an extraction is running, its files can't be replaced: say so instead of half-updating.
  SetOverwrite try
  ClearErrors
  File /r "${STAGE}\*.*"
  ${If} ${Errors}
    DetailPrint "Some files are in use by an extraction that is still running."
    DetailPrint "Wait for it to finish, then run this setup again."
    SetDetailsView show
    Abort
  ${EndIf}
  SetOverwrite on

  DetailPrint "Adding the Extract Audio menu to your videos..."
  nsExec::ExecToLog '"$PowerShell" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$INSTDIR\Install.ps1" -FromInstaller'
  Pop $0
  ${If} $0 != "0"
    DetailPrint "Couldn't add the menu (error $0)."
    SetDetailsView show
    Abort
  ${EndIf}

  WriteUninstaller "$INSTDIR\${UNINST_EXE}"
  WriteRegStr HKCU "$UninstKey" "DisplayName" "${APP}"
  WriteRegStr HKCU "$UninstKey" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "$UninstKey" "Publisher" "${PUBLISHER}"
  WriteRegStr HKCU "$UninstKey" "DisplayIcon" "$INSTDIR\icon.ico"
  WriteRegStr HKCU "$UninstKey" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "$UninstKey" "UninstallString" '"$INSTDIR\${UNINST_EXE}"'
  WriteRegStr HKCU "$UninstKey" "QuietUninstallString" '"$INSTDIR\${UNINST_EXE}" /S'
  WriteRegStr HKCU "$UninstKey" "URLInfoAbout" "${REPO}"
  WriteRegStr HKCU "$UninstKey" "HelpLink" "${REPO}"
  WriteRegDWORD HKCU "$UninstKey" "NoModify" 1
  WriteRegDWORD HKCU "$UninstKey" "NoRepair" 1
  SectionGetSize 0 $0
  WriteRegDWORD HKCU "$UninstKey" "EstimatedSize" $0
SectionEnd

; ---------- uninstall ----------
Section "Uninstall"
  DetailPrint "Removing the Extract Audio menu..."
  IfFileExists "$INSTDIR\Uninstall.ps1" 0 +3
    nsExec::ExecToLog '"$PowerShell" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$INSTDIR\Uninstall.ps1" -KeepFiles'
    Pop $0

  ; Everything except this uninstaller first, so it is still there if something is in use.
  FindFirst $0 $1 "$INSTDIR\*"
  ${DoWhile} $1 != ""
    ${If} $1 != "."
    ${AndIf} $1 != ".."
    ${AndIf} $1 != "${UNINST_EXE}"
      ${If} ${FileExists} "$INSTDIR\$1\*.*"
        RMDir /r "$INSTDIR\$1"
      ${Else}
        Delete "$INSTDIR\$1"
      ${EndIf}
    ${EndIf}
    FindNext $0 $1
  ${Loop}
  FindClose $0

  ; Anything left?
  StrCpy $2 ""
  FindFirst $0 $1 "$INSTDIR\*"
  ${DoWhile} $1 != ""
    ${If} $1 != "."
    ${AndIf} $1 != ".."
    ${AndIf} $1 != "${UNINST_EXE}"
      StrCpy $2 $1
    ${EndIf}
    FindNext $0 $1
  ${Loop}
  FindClose $0

  ${If} $2 == ""
    Delete "$INSTDIR\${UNINST_EXE}"
    RMDir "$INSTDIR"
    DeleteRegKey HKCU "$UninstKey"
  ${Else}
    DetailPrint "The menu was removed, but some files are in use by an extraction that is still running."
    DetailPrint "Wait for it to finish (or restart Windows), then remove Extract Audio again."
    SetDetailsView show
  ${EndIf}
SectionEnd
