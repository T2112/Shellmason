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
    $sep = [string][System.IO.Path]::DirectorySeparatorChar
    $rootFull = (Get-Full $Root).TrimEnd('\', '/')
    $candFull = Get-Full $Candidate
    if ($candFull.Equals($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $true
    }
    $prefix = $rootFull + $sep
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

function Test-DriveRoot([string] $Path) {
    $full = Get-Full $Path
    $root = [System.IO.Path]::GetPathRoot($full)
    if ([string]::IsNullOrWhiteSpace($root)) { return $false }
    $fullTrim = $full.TrimEnd('\', '/')
    $rootTrim = $root.TrimEnd('\', '/')
    if ($fullTrim.Equals($rootTrim, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    # C:\ trimmed with the wrong character becomes C:, which is still the drive root.
    if ($fullTrim -match '^[A-Za-z]:$') { return $true }
    return $false
}

function Assert-AncestorsNotReparse([string] $Path) {
    $current = Get-Full $Path
    while ($true) {
        $parent = [System.IO.Path]::GetDirectoryName($current)
        if ([string]::IsNullOrEmpty($parent)) { break }
        if ($parent.Equals($current, [System.StringComparison]::OrdinalIgnoreCase)) { break }
        if (Test-Reparse $parent) {
            throw "An ancestor of the install folder is a reparse point: $parent"
        }
        $current = $parent
    }
}

if (Test-DriveRoot $AppDir) { throw "Install folder is a drive root: $AppDir" }
Assert-AncestorsNotReparse $AppDir

$appRoot = (Get-Full $AppDir).TrimEnd('\', '/')
$backupRoot = (Get-Full $BackupFiles).TrimEnd('\', '/')
if (Test-DriveRoot $appRoot) { throw "Install folder is a drive root: $AppDir" }
if (-not (Test-UnderRoot $appRoot $appRoot)) { throw "Install folder path is not usable: $AppDir" }

# A hashtable is reliable on Windows PowerShell 5.1. HashSet.Contains can miss a match there.
$shipped = @{}
$manifestText = [System.IO.File]::ReadAllText($ManifestPath)
foreach ($line in ($manifestText -split '\r\n|\n|\r')) {
    $trimmed = $line.Trim()
    if ($trimmed.Length -lt 67) { continue }
    if ($trimmed.Substring(64, 2) -ne '  ') { continue }
    $name = ($trimmed.Substring(66).Trim() -replace '/', '\')
    if ($name.Length -gt 0) { $shipped[$name.ToLowerInvariant()] = $true }
}
# Setup copies the manifest into {app}. The manifest does not list itself.
$shipped['installmanifest.txt'] = $true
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

        $rel = $full.Substring($appRoot.Length).TrimStart('\', '/')
        if (-not $shipped.ContainsKey($rel.ToLowerInvariant())) {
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
