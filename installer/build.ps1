# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.

$ErrorActionPreference = "Stop"

$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$version = (Get-Content (Join-Path $root "VERSION") -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') {
    throw "VERSION must be major.minor.patch. Found '$version'."
}

$publish = Join-Path $root "artifacts\publish"
if (Test-Path $publish) {
    Remove-Item $publish -Recurse -Force
}

Write-Host "Publishing Shellmason $version (self-contained win-x64)"
dotnet publish (Join-Path $root "src\Shellmason\Shellmason.csproj") `
    --configuration Release `
    --runtime win-x64 `
    --self-contained true `
    -p:PublishSingleFile=false `
    -p:DebugSymbols=false `
    -p:DebugType=None `
    --output $publish
if ($LASTEXITCODE -ne 0) { throw "Publishing Shellmason failed." }

$hostOut = Join-Path $publish "elevated-host"
Write-Host "Publishing Shellmason.ElevatedHost (self-contained win-x64)"
dotnet publish (Join-Path $root "src\Shellmason.ElevatedHost\Shellmason.ElevatedHost.csproj") `
    --configuration Release `
    --runtime win-x64 `
    --self-contained true `
    -p:PublishSingleFile=false `
    -p:DebugSymbols=false `
    -p:DebugType=None `
    --output $hostOut
if ($LASTEXITCODE -ne 0) { throw "Publishing Shellmason.ElevatedHost failed." }

@(
    (Join-Path $publish "Shellmason.exe"),
    (Join-Path $publish "command-tree.json"),
    (Join-Path $hostOut "Shellmason.ElevatedHost.exe")
) | ForEach-Object {
    if (-not (Test-Path $_)) { throw "Publish output is missing $_." }
}

# PsGuiBuilder.installed stays the marker name. Installed copies look for this file beside the executable.
Set-Content -Path (Join-Path $publish "PsGuiBuilder.installed") -Value @"
Personal project by Thomas Schueler.
Developed on personal time using personal equipment.
Not related to any employment.
Version $version
"@ -Encoding ascii

Get-ChildItem $publish -Recurse -Filter *.pdb | Remove-Item -Force

# Names the upgrade may leave behind only when they are not in this publish.
$keepNames = Get-ChildItem -LiteralPath $publish -Recurse -File | Where-Object {
    $_.Name -like "mscordaccore_*.dll" -or $_.Name -like "mscordbi_*.dll"
} | ForEach-Object { $_.Name } | Sort-Object -Unique
$keepFile = Join-Path $PSScriptRoot "RuntimeKeep.txt"
Set-Content -LiteralPath $keepFile -Value ($keepNames -join "`r`n") -Encoding ascii
Write-Host "Wrote $($keepNames.Count) runtime keep names to $keepFile"

# Every file the installer copies into {app}. InstallManifest.txt is copied too,
# and setup compares that copy to this file, so the list does not include itself.
$manifestLines = New-Object System.Collections.Generic.List[string]
Get-ChildItem -LiteralPath $publish -Recurse -File | Sort-Object FullName | ForEach-Object {
    $full = $_.FullName
    $prefix = $publish.TrimEnd('\') + '\'
    if (-not $full.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Publish file is outside the publish folder: $full"
    }
    $rel = $full.Substring($prefix.Length)
    $hash = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant()
    $manifestLines.Add("$hash  $rel")
}
if ($manifestLines.Count -lt 1) { throw "The publish folder has no files to install." }
$manifestFile = Join-Path $PSScriptRoot "InstallManifest.txt"
$utf8 = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllLines($manifestFile, $manifestLines.ToArray(), $utf8)
Copy-Item -LiteralPath $manifestFile -Destination (Join-Path $publish "InstallManifest.txt") -Force
Write-Host "Wrote $($manifestLines.Count) install manifest lines to $manifestFile"
Write-Host "Manifest sample: $($manifestLines[0])"

$iscc = Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"
if (-not (Test-Path $iscc)) {
    $iscc = Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe"
}
if (-not (Test-Path $iscc)) {
    throw "Inno Setup 6 (ISCC.exe) was not found."
}

$publishIss = $publish.Replace('\', '/')
$rootIss = "$root".Replace('\', '/')
& $iscc "/DAppVersion=$version" "/DPublishDir=$publishIss" "/DRepoRoot=$rootIss" (Join-Path $PSScriptRoot "Shellmason.iss")
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed." }

$setup = Join-Path $root "artifacts\Shellmason-Setup-$version.exe"
if (-not (Test-Path $setup)) { throw "Installer was not created at $setup." }

$hash = (Get-FileHash $setup -Algorithm SHA256).Hash.ToLowerInvariant()
if ($hash -notmatch '^[0-9a-f]{64}$') { throw "SHA-256 for $(Split-Path -Leaf $setup) was not produced." }
$leaf = Split-Path $setup -Leaf
$checksumPath = "$setup.sha256"
Set-Content -Path $checksumPath -Value "$hash  $leaf" -Encoding ascii
if (-not (Test-Path -LiteralPath $checksumPath)) { throw "Checksum was not written for $leaf." }
Write-Host "Created $setup"
Write-Host "$hash  $leaf"
