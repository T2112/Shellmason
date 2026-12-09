# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# Compare {app} to the manifest shipped with setup. Exit 1 when a listed file
# is missing or has a different SHA-256, or when InstallManifest.txt itself
# differs from the copy setup extracted.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $AppDir,

    [Parameter(Mandatory = $true)]
    [string] $ManifestPath,

    [Parameter(Mandatory = $true)]
    [string] $ResultPath
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

trap {
    Set-Content -LiteralPath $ResultPath -Value ("check error: " + $_.Exception.Message) -Encoding ascii
    exit 1
}

$expected = @{}
foreach ($line in @(Get-Content -LiteralPath $ManifestPath)) {
    $line = $line.Trim()
    if ($line -match '^([0-9a-f]{64})  (.+)$') {
        $expected[$Matches[2].Trim()] = $Matches[1]
    }
}

$problems = New-Object System.Collections.Generic.List[string]
if ($expected.Count -lt 1) {
    $sample = ""
    $first = @(Get-Content -LiteralPath $ManifestPath -TotalCount 1)
    if ($first.Count -gt 0) { $sample = $first[0] }
    $problems.Add("manifest was empty. first line: [$sample]")
}

foreach ($rel in ($expected.Keys | Sort-Object)) {
    $path = Join-Path $AppDir ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $problems.Add("missing $rel")
        continue
    }
    $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($hash -ne $expected[$rel]) {
        $problems.Add("mismatch $rel")
    }
}

$installedManifest = Join-Path $AppDir "InstallManifest.txt"
if (-not (Test-Path -LiteralPath $installedManifest -PathType Leaf)) {
    $problems.Add("missing InstallManifest.txt")
}
elseif ((Resolve-Path -LiteralPath $installedManifest).Path -ne (Resolve-Path -LiteralPath $ManifestPath).Path) {
    $installedHash = (Get-FileHash -LiteralPath $installedManifest -Algorithm SHA256).Hash
    $shippedHash = (Get-FileHash -LiteralPath $ManifestPath -Algorithm SHA256).Hash
    if ($installedHash -ne $shippedHash) {
        $problems.Add("mismatch InstallManifest.txt")
    }
}

if ($problems.Count -gt 0) {
    Set-Content -LiteralPath $ResultPath -Value ($problems -join "`r`n") -Encoding ascii
    exit 1
}

exit 0
