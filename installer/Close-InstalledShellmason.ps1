# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# List or close Shellmason and the previous PsGuiBuilder program when they are
# running from the install folder. 0.3.0 and this version do not create a named
# mutex, so the setup finds them by the executable path.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $AppDir,

    [Parameter(Mandatory = $true)]
    [ValidateSet("List", "Close")]
    [string] $Mode,

    [Parameter(Mandatory = $true)]
    [string] $ListPath
)

$ErrorActionPreference = "Stop"

function Test-TargetPath {
    param([string] $Path, [string[]] $Targets)
    foreach ($target in $Targets) {
        if ($Path.Equals($target, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Test-WatchedProcessName {
    param([string] $Name)
    if ([string]::IsNullOrWhiteSpace($Name)) {
        return $false
    }
    if ($Name.Equals("Shellmason.exe", [System.StringComparison]::OrdinalIgnoreCase)) {
        return $true
    }
    if ($Name.Equals("PsGuiBuilder.exe", [System.StringComparison]::OrdinalIgnoreCase)) {
        return $true
    }
    return $Name.EndsWith("ElevatedHost.exe", [System.StringComparison]::OrdinalIgnoreCase)
}

function Test-RunningTarget {
    param($Process, [string[]] $Targets)
    $name = [string]$Process.Name
    if (-not (Test-WatchedProcessName $name)) {
        return $false
    }
    $path = [string]$Process.ExecutablePath
    # An empty or unreadable path is treated as a match. WMI hides some paths.
    if ([string]::IsNullOrWhiteSpace($path)) {
        return $true
    }
    return Test-TargetPath -Path $path -Targets $Targets
}

function Test-StillTarget {
    param([int] $ProcessId, [string[]] $Targets)
    $again = Get-CimInstance -ClassName Win32_Process -Filter "ProcessId=$ProcessId" -ErrorAction SilentlyContinue
    if ($null -eq $again) {
        return $false
    }
    return Test-RunningTarget -Process $again -Targets $Targets
}

$root = [System.IO.Path]::GetFullPath($AppDir).TrimEnd("\")
$targets = @(
    (Join-Path $root "PsGuiBuilder.exe"),
    (Join-Path $root "Shellmason.exe"),
    (Join-Path $root "elevated-host\PsGuiBuilder.ElevatedHost.exe"),
    (Join-Path $root "elevated-host\Shellmason.ElevatedHost.exe")
)

$running = @(Get-CimInstance -ClassName Win32_Process | Where-Object {
    Test-RunningTarget -Process $_ -Targets $targets
})

if ($Mode -eq "List") {
    $lines = foreach ($proc in $running) {
        "{0}|{1}" -f $proc.ProcessId, $proc.ExecutablePath
    }
    if ($null -eq $lines) {
        $lines = @()
    }
    Set-Content -LiteralPath $ListPath -Value $lines -Encoding ascii
    exit 0
}

foreach ($proc in $running) {
    if (-not (Test-StillTarget -ProcessId $proc.ProcessId -Targets $targets)) {
        continue
    }
    $live = Get-Process -Id $proc.ProcessId -ErrorAction SilentlyContinue
    if ($null -eq $live) {
        continue
    }
    try {
        [void]$live.CloseMainWindow()
    }
    catch {
    }
    if (-not $live.WaitForExit(4000)) {
        if (-not (Test-StillTarget -ProcessId $live.Id -Targets $targets)) {
            continue
        }
        Stop-Process -Id $live.Id -Force -ErrorAction SilentlyContinue
        try {
            [void]$live.WaitForExit(4000)
        }
        catch {
        }
    }
}

exit 0
