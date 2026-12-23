# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# After a restore, delete files under the install folder that the backup does not contain.
# The backup is the previous program tree. A reparse point is left alone and reported.

param(
    [Parameter(Mandatory = $true)]
    [string] $AppDir,
    [Parameter(Mandatory = $true)]
    [string] $BackupFiles
)

$ErrorActionPreference = "Stop"

function Test-Reparse([string] $Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    $item = Get-Item -LiteralPath $Path -Force
    return [bool]($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

if (-not (Test-Path -LiteralPath $AppDir -PathType Container)) {
    throw "Install folder is missing: $AppDir"
}
if (-not (Test-Path -LiteralPath $BackupFiles -PathType Container)) {
    throw "Backup files folder is missing: $BackupFiles"
}
if (Test-Reparse $AppDir) { throw "Install folder is a reparse point: $AppDir" }
if (Test-Reparse $BackupFiles) { throw "Backup files folder is a reparse point: $BackupFiles" }

$appRoot = (Resolve-Path -LiteralPath $AppDir).Path.TrimEnd('\')
$backupRoot = (Resolve-Path -LiteralPath $BackupFiles).Path.TrimEnd('\')
$removed = 0

Get-ChildItem -LiteralPath $appRoot -Recurse -Force -ErrorAction Stop | ForEach-Object {
    if ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing to follow a reparse point: $($_.FullName)"
    }
    if ($_.PSIsContainer) { return }
    $rel = $_.FullName.Substring($appRoot.Length).TrimStart('\')
    $kept = Join-Path $backupRoot $rel
    if (-not (Test-Path -LiteralPath $kept -PathType Leaf)) {
        Remove-Item -LiteralPath $_.FullName -Force
        $removed++
        Write-Output "Removed a file the restored version did not ship: $rel"
    }
}

Write-Output "Removed $removed file(s) the restored version did not ship."
