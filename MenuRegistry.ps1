# Registry work shared by Install.ps1 and Uninstall.ps1 (and tools\test.ps1, which points it at a
# test key). Everything lives under HKEY_CURRENT_USER\<Root>; the real install uses
# Root = 'Software\Classes' ($script:RegRoot). The list of video types lives only in
# Install.ps1: clean-up finds every Extract Audio menu key, whatever type it was added for.

$script:MenuKeyName = 'ExtractAudio'
$script:ShowLinkName = 'extractaudio-show'   # link the "done" notification opens: shows the new file
$script:AppId = 'ExtractAudio'               # the name Windows shows on the notification

# The real menu lives under Software\Classes. tools\test.ps1 sets EXTRACTAUDIO_TEST_REGROOT to move
# everything (including a test run of the installer) under Software\ExtractAudioTests instead;
# any other value is ignored, so the variable can never point the menu somewhere else.
$script:RegRoot = 'Software\Classes'
if ($env:EXTRACTAUDIO_TEST_REGROOT -like 'Software\ExtractAudioTests\*') { $script:RegRoot = $env:EXTRACTAUDIO_TEST_REGROOT }

# Removes the menu from every file type, plus the notification keys.
# Returns the file types whose menu was removed.
function Remove-ExtractAudioRegistry([string]$Root = $script:RegRoot) {
    $hkcu = [Microsoft.Win32.Registry]::CurrentUser
    $removed = New-Object System.Collections.Generic.List[string]
    $sfa = $hkcu.OpenSubKey("$Root\SystemFileAssociations")
    if ($sfa) {
        try { $types = $sfa.GetSubKeyNames() } finally { $sfa.Close() }
        foreach ($type in $types) {
            $path = "$Root\SystemFileAssociations\$type\shell\$script:MenuKeyName"
            $k = $hkcu.OpenSubKey($path)
            if ($k) {
                $k.Close()
                $hkcu.DeleteSubKeyTree($path, $false)
                $removed.Add($type)
            }
        }
    }
    $hkcu.DeleteSubKeyTree("$Root\$script:ShowLinkName", $false)
    $hkcu.DeleteSubKeyTree("$Root\AppUserModelId\$script:AppId", $false)
    return $removed.ToArray()
}

# Adds the cascading "Extract Audio" menu to each type. $Items: @{ Key; Label; Command }.
# MultiSelectModel=Player keeps the menu visible when more than 15 videos are selected
# (Windows hides it otherwise); Explorer still starts the command once per video.
function Add-ExtractAudioMenu([string[]]$Extensions, [object[]]$Items, [string]$Root = $script:RegRoot) {
    $hkcu = [Microsoft.Win32.Registry]::CurrentUser
    foreach ($ext in $Extensions) {
        $menu = "$Root\SystemFileAssociations\$ext\shell\$script:MenuKeyName"
        $k = $hkcu.CreateSubKey($menu)
        $k.SetValue('MUIVerb', 'Extract Audio')
        $k.SetValue('SubCommands', '')
        $k.SetValue('MultiSelectModel', 'Player')
        $k.Close()
        foreach ($it in $Items) {
            $sub = "$menu\shell\$($it.Key)"
            $sk = $hkcu.CreateSubKey($sub)
            $sk.SetValue('MUIVerb', $it.Label)
            $sk.SetValue('MultiSelectModel', 'Player')
            $sk.Close()
            $ck = $hkcu.CreateSubKey("$sub\command")
            $ck.SetValue('', $it.Command)
            $ck.Close()
        }
    }
}

# Gives the notification the name "Extract Audio" and its icon, and makes clicking it show the
# new file (through the launcher's Show command).
function Add-ExtractAudioNotifications([string]$LauncherExe, [string]$IconPath, [string]$Root = $script:RegRoot) {
    $hkcu = [Microsoft.Win32.Registry]::CurrentUser
    $a = $hkcu.CreateSubKey("$Root\AppUserModelId\$script:AppId")
    $a.SetValue('DisplayName', 'Extract Audio')
    if ($IconPath) { $a.SetValue('IconUri', $IconPath) }
    $a.Close()

    $p = $hkcu.CreateSubKey("$Root\$script:ShowLinkName")
    $p.SetValue('', 'URL:Extract Audio show in folder')
    $p.SetValue('URL Protocol', '')
    $p.Close()
    $c = $hkcu.CreateSubKey("$Root\$script:ShowLinkName\shell\open\command")
    $c.SetValue('', ('"{0}" Show "%1"' -f $LauncherExe))
    $c.Close()
}
