# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# After a restore, delete files the failed install copied that the backup does not contain.
# Walk one folder at a time. A recursive directory listing on Windows PowerShell 5.1
# can follow a directory junction. Check ReparsePoint before descending, and delete a
# file only when its full path stays under the install folder.

param(
    [Parameter(Mandatory = $true)]
    [string] $AppDir,
    [Parameter(Mandatory = $true)]
    [string] $BackupFiles,
    [Parameter(Mandatory = $true)]
    [string] $ManifestPath
)

$ErrorActionPreference = "Stop"

function Get-Full([string] $Path) {
    return [System.IO.Path]::GetFullPath($Path)
}

function Test-UnderRoot([string] $Root, [string] $Candidate) {
    $rootFull = (Get-Full $Root).TrimEnd('\')
    $candFull = Get-Full $Candidate
    if ($candFull.Equals($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $true
    }
    $prefix = $rootFull + '\'
    return $candFull.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)
}

function Test-Reparse([string] $Path) {
    $attrs = [System.IO.File]::GetAttributes($Path)
    return [bool]($attrs -band [System.IO.FileAttributes]::ReparsePoint)
}

if (-not (Test-Path -LiteralPath $AppDir -PathType Container)) {
    throw "Install folder is missing: $AppDir"
}
if (-not (Test-Path -LiteralPath $BackupFiles -PathType Container)) {
    throw "Backup files folder is missing: $BackupFiles"
}
if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
    throw "Install manifest is missing: $ManifestPath"
}
if (Test-Reparse $AppDir) { throw "Install folder is a reparse point: $AppDir" }
if (Test-Reparse $BackupFiles) { throw "Backup files folder is a reparse point: $BackupFiles" }

$appRoot = (Get-Full $AppDir).TrimEnd('\')
$backupRoot = (Get-Full $BackupFiles).TrimEnd('\')
if (-not (Test-UnderRoot $appRoot $appRoot)) { throw "Install folder path is not usable: $AppDir" }

$shipped = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($line in [System.IO.File]::ReadAllLines($ManifestPath)) {
    if ($line -match '^[0-9a-fA-F]{64}  (.+)$') {
        [void] $shipped.Add(($Matches[1] -replace '/', '\'))
    }
}
# Setup copies the manifest into {app}. The manifest does not list itself.
[void] $shipped.Add('InstallManifest.txt')
if ($shipped.Count -lt 2) { throw "Install manifest has no files: $ManifestPath" }

$removed = 0
$pending = New-Object System.Collections.Generic.Stack[string]
$pending.Push($appRoot)

while ($pending.Count -gt 0) {
    $dir = $pending.Pop()
    if (-not (Test-UnderRoot $appRoot $dir)) {
        throw "Refusing to walk outside the install folder: $dir"
    }
    if (Test-Reparse $dir) {
        Write-Output "Left a reparse point in place: $dir"
        continue
    }

    foreach ($entry in [System.IO.Directory]::EnumerateFileSystemEntries($dir)) {
        $full = Get-Full $entry
        if (-not (Test-UnderRoot $appRoot $full)) {
            throw "Path resolved outside the install folder: $entry"
        }
        if (Test-Reparse $full) {
            Write-Output "Left a reparse point in place: $full"
            continue
        }
        $attrs = [System.IO.File]::GetAttributes($full)
        if ($attrs -band [System.IO.FileAttributes]::Directory) {
            $pending.Push($full)
            continue
        }

        $rel = $full.Substring($appRoot.Length).TrimStart('\')
        if (-not $shipped.Contains($rel)) {
            continue
        }
        $kept = Join-Path $backupRoot $rel
        if (Test-Path -LiteralPath $kept -PathType Leaf) {
            continue
        }
        if (-not (Test-UnderRoot $appRoot $full)) {
            throw "Refusing to delete a path outside the install folder: $full"
        }
        if (Test-Reparse $full) {
            Write-Output "Left a reparse point in place: $full"
            continue
        }
        Remove-Item -LiteralPath $full -Force
        $removed++
        Write-Output "Removed a file from the failed install: $rel"
    }
}

Write-Output "Removed $removed file(s) from the failed install."
