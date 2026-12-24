# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# Resolve the interactive user's temp folder from that user's SID and registry.
# TEMP is read without expanding it in the elevated process. User-specific
# names are expanded from that user's ProfileImagePath.
# The result is written only to the admin-only output file setup passes in.
# A standard user does not write this file.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $OutFile
)

$ErrorActionPreference = "Stop"

trap {
    $message = "{0}" -f $_.Exception.Message
    try {
        [System.IO.File]::WriteAllText("$OutFile.err", $message)
    } catch {}
    exit 1
}

function Get-UnexpandedValue([Microsoft.Win32.RegistryKey] $Key, [string] $Name) {
    if ($null -eq $Key) { return $null }
    $value = $Key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    if ($null -eq $value) { return $null }
    return [string] $value
}

function Expand-FromProfile([string] $Value, [string] $UserProfile) {
    $systemRoot = [Environment]::GetFolderPath("Windows")
    $drive = [System.IO.Path]::GetPathRoot($systemRoot).TrimEnd('\')
    $replacements = [ordered]@{
        "SystemDrive" = $drive
        "SystemRoot" = $systemRoot
        "windir" = $systemRoot
    }
    if (-not [string]::IsNullOrWhiteSpace($UserProfile)) {
        if ($UserProfile -match '^[A-Za-z]:\\') {
            $drive = [System.IO.Path]::GetPathRoot($UserProfile).TrimEnd('\')
            $replacements["SystemDrive"] = $drive
        }
        $homePath = $UserProfile
        if ($UserProfile.StartsWith($drive, [StringComparison]::OrdinalIgnoreCase)) {
            $homePath = $UserProfile.Substring($drive.Length)
        }
        $replacements["USERPROFILE"] = $UserProfile
        $replacements["HOMEDRIVE"] = $drive
        $replacements["HOMEPATH"] = $homePath
        $replacements["LOCALAPPDATA"] = Join-Path $UserProfile "AppData\Local"
        $replacements["APPDATA"] = Join-Path $UserProfile "AppData\Roaming"
    }
    $expanded = $Value
    foreach ($name in @($replacements.Keys)) {
        $expanded = [regex]::Replace(
        $expanded,
        [regex]::Escape("%$name%"),
        [string] $replacements[$name],
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    }
    if ($expanded -match "%[^%]+%") {
        throw "Temp path uses an environment name that is not expanded from the user's profile: $expanded"
    }
    return $expanded
}

$session = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
$explorer = @(Get-Process -Name "explorer" -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $session })
if ($explorer.Count -lt 1) {
    throw "No explorer process in session $session."
}

$cim = Get-CimInstance -ClassName Win32_Process -Filter "ProcessId=$($explorer[0].Id)"
$owner = Invoke-CimMethod -InputObject $cim -MethodName GetOwnerSid
if (-not $owner -or [string]::IsNullOrWhiteSpace($owner.Sid)) {
    throw "Could not read the interactive user's SID."
}
$sid = $owner.Sid

$profileKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey("SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid")
try {
    $userProfile = Get-UnexpandedValue $profileKey "ProfileImagePath"
}
finally {
    if ($profileKey) { $profileKey.Dispose() }
}
if ([string]::IsNullOrWhiteSpace($userProfile)) {
    throw "No profile path for $sid."
}
$userProfile = Expand-FromProfile $userProfile ""
$userProfile = $userProfile.Trim().TrimEnd('\')

$temp = $null
$envKey = [Microsoft.Win32.Registry]::Users.OpenSubKey("$sid\Environment")
try {
    $temp = Get-UnexpandedValue $envKey "TEMP"
    if ([string]::IsNullOrWhiteSpace($temp)) {
        $temp = Get-UnexpandedValue $envKey "TMP"
    }
}
finally {
    if ($envKey) { $envKey.Dispose() }
}
if ([string]::IsNullOrWhiteSpace($temp)) {
    $temp = Join-Path $userProfile "AppData\Local\Temp"
}
$temp = Expand-FromProfile $temp $userProfile
$temp = $temp.Trim().TrimEnd('\')
if ($temp.StartsWith("\\") -or ($temp -notmatch "^[A-Za-z]:\\")) {
    throw "Interactive user temp is not a local path."
}

$utf8 = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($OutFile, $temp, $utf8)
