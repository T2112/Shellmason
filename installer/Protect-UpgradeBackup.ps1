# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# The upgrade backup lives under Program Files. Lock it to Administrators and
# SYSTEM, or refuse a folder a user could have rewritten. A reparse point
# anywhere on the path, or inside files\, is refused.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("Lock", "Check", "Remove")]
    [string] $Mode,

    [Parameter(Mandatory = $true)]
    [string] $Path,

    [string] $ErrorLog
)

# Windows PowerShell 5.1 on Windows 11 24H2 reports duplicate AccessControl
# type data the first time that type is used. Load it before the error trap.
$ErrorActionPreference = "Continue"
try { Remove-TypeData -TypeName System.Security.AccessControl.ObjectSecurity -ErrorAction SilentlyContinue } catch {}
try { $null = New-Object System.Security.AccessControl.DirectorySecurity } catch {}
$ErrorActionPreference = "Stop"

trap {
    if ($ErrorLog) {
        Set-Content -LiteralPath $ErrorLog -Value ("{0}" -f $_.Exception.Message) -Encoding Ascii
    }
    exit 1
}
$AdminSid = "S-1-5-32-544"
$SystemSid = "S-1-5-18"
$TrustedInstallerSid = "S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464"
$AllowedOwners = @($AdminSid, $SystemSid, $TrustedInstallerSid)

function Test-ReparsePoint([string] $ItemPath) {
    if (-not (Test-Path -LiteralPath $ItemPath)) {
        return $false
    }
    $item = Get-Item -LiteralPath $ItemPath -Force
    return [bool]($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
}

function Assert-NoReparseOnChain([string] $ItemPath) {
    $current = [System.IO.Path]::GetFullPath($ItemPath)
    while ($true) {
        if ((Test-Path -LiteralPath $current) -and (Test-ReparsePoint $current)) {
            throw "Reparse point: $current"
        }
        $parent = Split-Path -Parent $current
        if ([string]::IsNullOrEmpty($parent) -or ($parent -eq $current)) {
            break
        }
        $current = $parent
    }
}

function Assert-NoReparse([string] $Root) {
    Assert-NoReparseOnChain $Root
    $marker = Join-Path $Root "BACKUP.COMPLETE"
    $files = Join-Path $Root "files"
    foreach ($candidate in @($marker, $files)) {
        if (Test-Path -LiteralPath $candidate) {
            Assert-NoReparseOnChain $candidate
        }
    }
    if (Test-Path -LiteralPath $files) {
        Get-ChildItem -LiteralPath $files -Recurse -Force -ErrorAction Stop | ForEach-Object {
            if ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                throw "Reparse point: $($_.FullName)"
            }
        }
    }
}

function Get-OwnerSid([string] $ItemPath) {
    $acl = Get-Acl -LiteralPath $ItemPath
    $owner = $acl.GetOwner([System.Security.Principal.SecurityIdentifier])
    if ($null -eq $owner) {
        $account = $acl.GetOwner([System.Security.Principal.NTAccount])
        $owner = $account.Translate([System.Security.Principal.SecurityIdentifier])
    }
    return $owner.Value
}

function Assert-ParentNotWritableByUsers([string] $Root) {
    $parent = Split-Path -Parent $Root
    if ([string]::IsNullOrWhiteSpace($parent)) {
        throw "Backup folder has no parent."
    }
    Assert-NoReparseOnChain $parent
    $acl = Get-Acl -LiteralPath $parent
    $blocked = @("S-1-5-32-545", "S-1-5-11")
    $create = [int](
        [System.Security.AccessControl.FileSystemRights]::CreateFiles -bor
        [System.Security.AccessControl.FileSystemRights]::CreateDirectories -bor
        [System.Security.AccessControl.FileSystemRights]::WriteData -bor
        [System.Security.AccessControl.FileSystemRights]::AppendData -bor
        [System.Security.AccessControl.FileSystemRights]::Write -bor
        [System.Security.AccessControl.FileSystemRights]::Modify -bor
        [System.Security.AccessControl.FileSystemRights]::FullControl)
    foreach ($rule in $acl.Access) {
        if ($rule.AccessControlType -ne "Allow") { continue }
        $sid = $rule.IdentityReference.Value
        if ($rule.IdentityReference -isnot [System.Security.Principal.SecurityIdentifier]) {
            try { $sid = $rule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value }
            catch { continue }
        }
        if (($blocked -contains $sid) -and (([int]$rule.FileSystemRights -band $create) -ne 0)) {
            throw "Users or Authenticated Users can create items in $parent ($sid rights=$([int]$rule.FileSystemRights))."
        }
    }
}

function Assert-AdminOwner([string] $ItemPath) {
    if (-not (Test-Path -LiteralPath $ItemPath)) {
        return
    }
    $sid = Get-OwnerSid $ItemPath
    if ($AllowedOwners -notcontains $sid) {
        throw "Owner of $ItemPath is $sid."
    }
}

if ($Mode -eq "Remove") {
    if (-not (Test-Path -LiteralPath $Path)) { exit 0 }
    Assert-NoReparse $Path
    Remove-Item -LiteralPath $Path -Recurse -Force
    exit 0
}

if ($Mode -eq "Lock") {
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    Assert-NoReparse $Path
    Assert-ParentNotWritableByUsers $Path
    & icacls.exe $Path /inheritance:r | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "icacls /inheritance:r failed: $LASTEXITCODE" }
    & icacls.exe $Path /remove:g "*S-1-5-32-545" "*S-1-5-11" "*S-1-1-0" "*${AdminSid}" "*${SystemSid}" | Out-Null
    & icacls.exe $Path /grant:r "*${AdminSid}:(OI)(CI)F" "*${SystemSid}:(OI)(CI)F" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "icacls /grant failed: $LASTEXITCODE" }
    & takeown.exe /F $Path /A /R /D Y | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "takeown failed: $LASTEXITCODE" }
    exit 0
}

Assert-NoReparse $Path
Assert-ParentNotWritableByUsers $Path
$acl = Get-Acl -LiteralPath $Path
if (-not $acl.AreAccessRulesProtected) {
    throw "Backup folder still inherits access."
}
foreach ($rule in $acl.Access) {
    $sid = $rule.IdentityReference.Value
    if ($rule.IdentityReference -isnot [System.Security.Principal.SecurityIdentifier]) {
        try {
            $sid = $rule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value
        }
        catch {
            throw "Backup folder grants $($rule.IdentityReference.Value)."
        }
    }
    if (($sid -ne $AdminSid) -and ($sid -ne $SystemSid)) {
        throw "Backup folder grants $sid."
    }
}
Assert-AdminOwner $Path
Assert-AdminOwner (Join-Path $Path "files")
Assert-AdminOwner (Join-Path $Path "BACKUP.COMPLETE")
if (Test-Path -LiteralPath (Join-Path $Path "files")) {
    Get-ChildItem -LiteralPath (Join-Path $Path "files") -Recurse -Force | ForEach-Object {
        Assert-AdminOwner $_.FullName
    }
}
exit 0
