# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# Install the real 0.3.0 release, lock a shared DLL so the new setup fails while
# copying, and require the previous program files to come back unchanged.
# Then start PsGuiBuilder.exe and a shortcut to it.

$ErrorActionPreference = "Stop"

$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$version = (Get-Content (Join-Path $root "VERSION") -Raw).Trim()
$setup = Join-Path $root "artifacts\Shellmason-Setup-$version.exe"
if (-not (Test-Path -LiteralPath $setup)) {
    throw "Installer was not found at $setup."
}

$work = Join-Path $env:RUNNER_TEMP "shellmason-rollback"
$install = Join-Path $work "app"
$oldSetup = Join-Path $work "Shellmason-Setup-0.3.0.exe"
$log = Join-Path $work "failed-upgrade.log"
New-Item -ItemType Directory -Force -Path $work | Out-Null

Write-Host "Downloading Shellmason 0.3.0"
Invoke-WebRequest -Uri "https://github.com/T2112/Shellmason/releases/download/v0.3.0/Shellmason-Setup-0.3.0.exe" -OutFile $oldSetup

Write-Host "Installing 0.3.0 to $install"
$old = Start-Process -FilePath $oldSetup -ArgumentList @(
    "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=$install"
) -Wait -PassThru
if ($old.ExitCode -ne 0) { throw "0.3.0 setup exited $($old.ExitCode)." }

$exe = Join-Path $install "PsGuiBuilder.exe"
if (-not (Test-Path -LiteralPath $exe)) { throw "0.3.0 did not install PsGuiBuilder.exe." }

function RelativePath([string] $base, [string] $full) {
    $prefix = $base.TrimEnd('\') + '\'
    if ($full.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $full.Substring($prefix.Length)
    }
    return $full
}

$before = @{}
Get-ChildItem -LiteralPath $install -Recurse -File | ForEach-Object {
    $before[(RelativePath $install $_.FullName)] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
}

$publish = Join-Path $root "artifacts\publish"
$late = Get-ChildItem -LiteralPath $install -Recurse -File | Where-Object {
    $rel = RelativePath $install $_.FullName
    Test-Path -LiteralPath (Join-Path $publish $rel)
} | Sort-Object Name | Select-Object -Last 1
if ($null -eq $late) { throw "No file from 0.3.0 is also in the new publish folder." }
Write-Host "Locking $($late.FullName)"

$lockScript = Join-Path $work "hold-lock.ps1"
Set-Content -LiteralPath $lockScript -Encoding ascii -Value @'
param([string] $Path)
# Read sharing lets the upgrade backup copy the file. The installer still cannot replace it.
$stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
try { Wait-Event -Timeout 900 } finally { $stream.Dispose() }
'@
$locker = Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoProfile", "-File", $lockScript, "-Path", $late.FullName) -PassThru -WindowStyle Hidden
Start-Sleep -Seconds 2

try {
    if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log -Force }
    Write-Host "Running $setup and expecting the copy to fail"
    $upgrade = Start-Process -FilePath $setup -ArgumentList @(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/CLOSEAPPLICATIONS",
        "/RELAUNCH", "/DIR=$install", "/LOG=$log"
    ) -Wait -PassThru
    Write-Host "Upgrade exit code $($upgrade.ExitCode)"
    if ($upgrade.ExitCode -eq 0) { throw "The upgrade was expected to fail while $([IO.Path]::GetFileName($late.FullName)) was locked." }

    $missing = New-Object System.Collections.Generic.List[string]
    foreach ($rel in $before.Keys) {
        $path = Join-Path $install $rel
        if (-not (Test-Path -LiteralPath $path)) {
            $missing.Add($rel)
            continue
        }
        $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        if ($hash -ne $before[$rel]) { $missing.Add("$rel hash changed") }
    }
    if ($missing.Count -gt 0) {
        throw "The previous install was not restored:`n$($missing -join "`n")"
    }
    if (Test-Path -LiteralPath (Join-Path $install "Shellmason.exe")) {
        throw "Shellmason.exe was left behind after the failed upgrade."
    }

    $deadline = (Get-Date).AddSeconds(20)
    $relaunched = @()
    do {
        $relaunched = @(Get-Process -Name "PsGuiBuilder" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
        if ($relaunched.Count -ge 1) { break }
        Start-Sleep -Milliseconds 500
    } while ((Get-Date) -lt $deadline)
    if ($relaunched.Count -lt 1) { throw "The failed in-app upgrade did not reopen PsGuiBuilder.exe." }
    if ($relaunched.Count -gt 1) { throw "The failed upgrade opened more than one PsGuiBuilder.exe." }
    $relaunched | Stop-Process -Force
    Start-Sleep -Seconds 1

    $shortcut = Join-Path $work "PsGuiBuilder.lnk"
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($shortcut)
    $link.TargetPath = $exe
    $link.WorkingDirectory = $install
    $link.Save()
    Start-Process -FilePath $shortcut | Out-Null
    $deadline = (Get-Date).AddSeconds(20)
    $fromShortcut = @()
    do {
        $fromShortcut = @(Get-Process -Name "PsGuiBuilder" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
        if ($fromShortcut.Count -ge 1) { break }
        Start-Sleep -Milliseconds 500
    } while ((Get-Date) -lt $deadline)
    if ($fromShortcut.Count -lt 1) { throw "The shortcut did not start PsGuiBuilder.exe." }
    Start-Sleep -Seconds 3
    $still = @(Get-Process -Name "PsGuiBuilder" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe -and -not $_.HasExited })
    if ($still.Count -lt 1) { throw "PsGuiBuilder.exe exited immediately after the shortcut started it." }
    $still | Stop-Process -Force
    Write-Host "Failed upgrade restored 0.3.0 and the program started."
}
finally {
    if ($locker -and -not $locker.HasExited) { Stop-Process -Id $locker.Id -Force -ErrorAction SilentlyContinue }
    Get-Process -Name "PsGuiBuilder" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    $unins = Join-Path $install "unins000.exe"
    if (Test-Path -LiteralPath $unins) {
        Start-Process -FilePath $unins -ArgumentList @("/VERYSILENT", "/NORESTART") -Wait -ErrorAction SilentlyContinue
    }
}
