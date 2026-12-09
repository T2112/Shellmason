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

$root = [System.IO.Path]::GetFullPath($AppDir).TrimEnd("\")
$targets = @(
    (Join-Path $root "PsGuiBuilder.exe"),
    (Join-Path $root "Shellmason.exe"),
    (Join-Path $root "elevated-host\PsGuiBuilder.ElevatedHost.exe"),
    (Join-Path $root "elevated-host\Shellmason.ElevatedHost.exe")
)

$running = @(Get-CimInstance -ClassName Win32_Process | Where-Object {
    $path = $_.ExecutablePath
    -not [string]::IsNullOrWhiteSpace($path) -and (Test-TargetPath -Path $path -Targets $targets)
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
        Stop-Process -Id $live.Id -Force -ErrorAction SilentlyContinue
        try {
            [void]$live.WaitForExit(4000)
        }
        catch {
        }
    }
}

exit 0
