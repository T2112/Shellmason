# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# The setup log folder is created by elevated setup. Administrators and SYSTEM
# can write it. Users can read it. Setup refuses a folder that is already a
# reparse point or that a non-admin account owns.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $Path,

    [string] $ErrorLog
)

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
$UsersSid = "S-1-5-32-545"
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

function Get-OwnerSid([string] $ItemPath) {
    $acl = Get-Acl -LiteralPath $ItemPath
    $owner = $acl.GetOwner([System.Security.Principal.SecurityIdentifier])
    if ($null -eq $owner) {
        $account = $acl.GetOwner([System.Security.Principal.NTAccount])
        $owner = $account.Translate([System.Security.Principal.SecurityIdentifier])
    }
    return $owner.Value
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

function Assert-ExistingSafe([string] $ItemPath) {
    if (-not (Test-Path -LiteralPath $ItemPath)) {
        return
    }
    Assert-NoReparseOnChain $ItemPath
    Assert-AdminOwner $ItemPath
}

$full = [System.IO.Path]::GetFullPath($Path)
if ($full.StartsWith("\\")) {
    throw "Setup log folder is a UNC path: $full"
}
Assert-NoReparseOnChain $full
$parent = Split-Path -Parent $full
Assert-ExistingSafe $parent
Assert-ExistingSafe $full

if (-not (Test-Path -LiteralPath $parent)) {
    New-Item -ItemType Directory -Path $parent | Out-Null
}
if (-not (Test-Path -LiteralPath $full)) {
    New-Item -ItemType Directory -Path $full | Out-Null
}

Assert-NoReparseOnChain $full
& icacls.exe $parent /inheritance:r | Out-Null
if ($LASTEXITCODE -ne 0) { throw "icacls /inheritance:r failed for $parent : $LASTEXITCODE" }
& icacls.exe $parent /grant:r "*${AdminSid}:(OI)(CI)F" "*${SystemSid}:(OI)(CI)F" "*${UsersSid}:(OI)(CI)RX" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "icacls /grant failed for $parent : $LASTEXITCODE" }
& icacls.exe $full /inheritance:r | Out-Null
if ($LASTEXITCODE -ne 0) { throw "icacls /inheritance:r failed for $full : $LASTEXITCODE" }
& icacls.exe $full /grant:r "*${AdminSid}:(OI)(CI)F" "*${SystemSid}:(OI)(CI)F" "*${UsersSid}:(OI)(CI)RX" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "icacls /grant failed for $full : $LASTEXITCODE" }
& takeown.exe /F $parent /A | Out-Null
if ($LASTEXITCODE -ne 0) { throw "takeown failed for $parent : $LASTEXITCODE" }
& takeown.exe /F $full /A | Out-Null
if ($LASTEXITCODE -ne 0) { throw "takeown failed for $full : $LASTEXITCODE" }

Assert-NoReparseOnChain $full
Assert-AdminOwner $parent
Assert-AdminOwner $full
foreach ($folder in @($parent, $full)) {
    $acl = Get-Acl -LiteralPath $folder
    if (-not $acl.AreAccessRulesProtected) {
        throw "Setup log folder still inherits access: $folder"
    }
    foreach ($rule in $acl.Access) {
        $sid = $rule.IdentityReference.Value
        if ($rule.IdentityReference -isnot [System.Security.Principal.SecurityIdentifier]) {
            $sid = $rule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value
        }
        if (($sid -ne $AdminSid) -and ($sid -ne $SystemSid) -and ($sid -ne $UsersSid)) {
            throw "Setup log folder grants $sid."
        }
        if (($sid -eq $UsersSid) -and ($rule.FileSystemRights.ToString() -match "Write|Delete|Modify|FullControl|Create")) {
            throw "Users can write the setup log folder: $folder"
        }
    }
}
exit 0
