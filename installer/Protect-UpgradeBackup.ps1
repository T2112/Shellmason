# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# Lock the upgrade backup so only Administrators and SYSTEM can change it,
# or refuse a backup that a user could have rewritten.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("Lock", "Check")]
    [string] $Mode,

    [Parameter(Mandatory = $true)]
    [string] $Path
)

$ErrorActionPreference = "Stop"
$AdminSid = "S-1-5-32-544"
$SystemSid = "S-1-5-18"

function Test-ReparsePoint([string] $ItemPath) {
    if (-not (Test-Path -LiteralPath $ItemPath)) {
        return $false
    }
    $item = Get-Item -LiteralPath $ItemPath -Force
    return [bool]($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
}

function Assert-NoReparse([string] $Root) {
    if (Test-ReparsePoint $Root) {
        throw "Reparse point: $Root"
    }
    $marker = Join-Path $Root "BACKUP.COMPLETE"
    $files = Join-Path $Root "files"
    foreach ($candidate in @($marker, $files)) {
        if ((Test-Path -LiteralPath $candidate) -and (Test-ReparsePoint $candidate)) {
            throw "Reparse point: $candidate"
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

if ($Mode -eq "Lock") {
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    Assert-NoReparse $Path
    & icacls.exe $Path /inheritance:r | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "icacls /inheritance:r failed: $LASTEXITCODE" }
    # Drop common non-admin grants when they are present. A missing SID is not fatal.
    & icacls.exe $Path /remove:g "*S-1-5-32-545" "*S-1-5-11" "*S-1-1-0" "*S-1-5-32-544" "*S-1-5-18" | Out-Null
    & icacls.exe $Path /grant:r "*${AdminSid}:(OI)(CI)F" "*${SystemSid}:(OI)(CI)F" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "icacls /grant failed: $LASTEXITCODE" }
    exit 0
}

Assert-NoReparse $Path
$acl = Get-Acl -LiteralPath $Path
if (-not $acl.AreAccessRulesProtected) {
    throw "Backup folder still inherits access."
}
$allowed = @($AdminSid, $SystemSid)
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
    if ($allowed -notcontains $sid) {
        throw "Backup folder grants $sid."
    }
}
exit 0
