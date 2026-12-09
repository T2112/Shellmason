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
dotnet publish (Join-Path $root "src\PsGuiBuilder\PsGuiBuilder.csproj") `
    --configuration Release `
    --runtime win-x64 `
    --self-contained true `
    -p:PublishSingleFile=false `
    -p:DebugSymbols=false `
    -p:DebugType=None `
    --output $publish
if ($LASTEXITCODE -ne 0) { throw "Publishing Shellmason failed." }

$hostOut = Join-Path $publish "elevated-host"
Write-Host "Publishing PsGuiBuilder.ElevatedHost (self-contained win-x64)"
dotnet publish (Join-Path $root "src\PsGuiBuilder.ElevatedHost\PsGuiBuilder.ElevatedHost.csproj") `
    --configuration Release `
    --runtime win-x64 `
    --self-contained true `
    -p:PublishSingleFile=false `
    -p:DebugSymbols=false `
    -p:DebugType=None `
    --output $hostOut
if ($LASTEXITCODE -ne 0) { throw "Publishing PsGuiBuilder.ElevatedHost failed." }

@(
    (Join-Path $publish "Shellmason.exe"),
    (Join-Path $publish "command-tree.json"),
    (Join-Path $hostOut "PsGuiBuilder.ElevatedHost.exe")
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

$iscc = Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"
if (-not (Test-Path $iscc)) {
    $iscc = Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe"
}
if (-not (Test-Path $iscc)) {
    throw "Inno Setup 6 (ISCC.exe) was not found."
}

$publishIss = $publish.Replace('\', '/')
$rootIss = "$root".Replace('\', '/')
& $iscc "/DAppVersion=$version" "/DPublishDir=$publishIss" "/DRepoRoot=$rootIss" (Join-Path $PSScriptRoot "PsGuiBuilder.iss")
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
