# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# Resolve the interactive user's temp folder from that user's SID and registry.
# The result is written only to the admin-only output file setup passes in.
# A standard user does not write this file.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $OutFile
)

$ErrorActionPreference = "Stop"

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
$profile = (Get-ItemProperty -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid").ProfileImagePath
if ([string]::IsNullOrWhiteSpace($profile)) {
    throw "No profile path for $sid."
}

$temp = $null
$envKey = "Registry::HKEY_USERS\$sid\Environment"
if (Test-Path -LiteralPath $envKey) {
    $temp = (Get-ItemProperty -LiteralPath $envKey -ErrorAction SilentlyContinue).TEMP
    if ([string]::IsNullOrWhiteSpace($temp)) {
        $temp = (Get-ItemProperty -LiteralPath $envKey -ErrorAction SilentlyContinue).TMP
    }
}
if ([string]::IsNullOrWhiteSpace($temp)) {
    $temp = Join-Path $profile "AppData\Local\Temp"
}
$temp = $temp.Replace("%USERPROFILE%", $profile).Replace("%userprofile%", $profile)
$temp = [Environment]::ExpandEnvironmentVariables($temp)
$temp = $temp.Trim().TrimEnd("\")
if ($temp.StartsWith("\\") -or ($temp -notmatch "^[A-Za-z]:\\")) {
    throw "Interactive user temp is not a local path."
}

$utf8 = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($OutFile, $temp, $utf8)
