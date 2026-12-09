# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# Install the real 0.3.0 release, lock a shared DLL so the new setup fails while
# copying, and require the previous program files to come back. The window title
# has to be Shellmason. A second run copies setup into %TEMP%\Shellmason-update-<guid>,
# uses the 0.3.0 updater arguments, and kills the program before setup starts,
# the way that updater quits. It requires a relaunch after an abort and after success.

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
New-Item -ItemType Directory -Force -Path $work | Out-Null

function Wait-Setup([System.Diagnostics.Process] $Process, [string] $Label) {
    if (-not $Process.WaitForExit(240000)) {
        Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue
        throw "$Label timed out after 240 seconds."
    }
}

function Stop-App {
    Get-Process -Name "PsGuiBuilder", "Shellmason" -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1
}

function Uninstall-TestApp {
    Stop-App
    $unins = Join-Path $install "unins000.exe"
    if (Test-Path -LiteralPath $unins) {
        $proc = Start-Process -FilePath $unins -ArgumentList @("/VERYSILENT", "/NORESTART") -PassThru
        Wait-Setup $proc "Uninstall"
    }
}

function Install-030 {
    if (Test-Path -LiteralPath $install) {
        Uninstall-TestApp
        if (Test-Path -LiteralPath $install) {
            Remove-Item -LiteralPath $install -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    Write-Host "Installing 0.3.0 to $install"
    $old = Start-Process -FilePath $oldSetup -ArgumentList @(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=$install"
    ) -PassThru
    Wait-Setup $old "0.3.0 setup"
    if ($old.ExitCode -ne 0) { throw "0.3.0 setup exited $($old.ExitCode)." }
    $exe = Join-Path $install "PsGuiBuilder.exe"
    if (-not (Test-Path -LiteralPath $exe)) { throw "0.3.0 did not install PsGuiBuilder.exe." }
}

function RelativePath([string] $base, [string] $full) {
    $prefix = $base.TrimEnd('\') + '\'
    if ($full.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $full.Substring($prefix.Length)
    }
    return $full
}

function Wait-MainWindow([string] $ProcessName, [string] $ExePath) {
    $deadline = (Get-Date).AddSeconds(30)
    do {
        $procs = @(Get-Process -Name $ProcessName -ErrorAction SilentlyContinue | Where-Object {
            try { $_.Path -eq $ExePath } catch { $false }
        })
        foreach ($proc in $procs) {
            $proc.Refresh()
            if ($proc.MainWindowTitle -eq "Shellmason") {
                return $proc
            }
        }
        Start-Sleep -Milliseconds 500
    } while ((Get-Date) -lt $deadline)
    throw "No $ProcessName window titled Shellmason for $ExePath."
}

function Assert-Restored($Before) {
    $missing = New-Object System.Collections.Generic.List[string]
    foreach ($rel in $Before.Keys) {
        $path = Join-Path $install $rel
        if (-not (Test-Path -LiteralPath $path)) {
            $missing.Add($rel)
            continue
        }
        $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        if ($hash -ne $Before[$rel]) { $missing.Add("$rel hash changed") }
    }
    if ($missing.Count -gt 0) {
        throw "The previous install was not restored:`n$($missing -join "`n")"
    }
    if (Test-Path -LiteralPath (Join-Path $install "Shellmason.exe")) {
        throw "Shellmason.exe was left behind after the failed upgrade."
    }
}

function Select-FileToLock {
    $shared = @(Get-ChildItem -LiteralPath $install -Recurse -File | Where-Object {
        $rel = RelativePath $install $_.FullName
        Test-Path -LiteralPath (Join-Path $publish $rel)
    })
    if ($shared.Count -eq 0) { throw "No file from 0.3.0 is also in the new publish folder." }
    $dll = $shared | Where-Object { $_.Name -eq "coreclr.dll" } | Select-Object -First 1
    if ($null -eq $dll) {
        $dll = $shared | Where-Object { $_.Extension -eq ".dll" } | Sort-Object Name | Select-Object -Last 1
    }
    if ($null -ne $dll) { return $dll }
    return $shared | Sort-Object Name | Select-Object -Last 1
}

function Start-FileLock([string] $Path) {
    $lockScript = Join-Path $work "hold-lock.ps1"
    Set-Content -LiteralPath $lockScript -Encoding ascii -Value @'
param([string] $LockedPath)
# Read sharing lets the upgrade backup copy the file. The installer still cannot replace it.
$stream = [System.IO.File]::Open($LockedPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
try { Start-Sleep -Seconds 120 } finally { $stream.Dispose() }
'@
    return Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoProfile", "-File", $lockScript, "-LockedPath", $Path) -PassThru -WindowStyle Hidden
}

Write-Host "Downloading Shellmason 0.3.0"
Invoke-WebRequest -Uri "https://github.com/T2112/Shellmason/releases/download/v0.3.0/Shellmason-Setup-0.3.0.exe" -OutFile $oldSetup
$publish = Join-Path $root "artifacts\publish"

function Invoke-FailedUpgrade([string] $Label, [string[]] $SetupArgs, [string] $ExpectExe) {
    Install-030
    $exe = Join-Path $install "PsGuiBuilder.exe"
    $before = @{}
    Get-ChildItem -LiteralPath $install -Recurse -File | ForEach-Object {
        $before[(RelativePath $install $_.FullName)] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
    $late = Select-FileToLock
    Write-Host "$Label locking $($late.Name)"
    $locker = Start-FileLock $late.FullName
    Start-Sleep -Seconds 2
    $log = Join-Path $work "$Label.log"
    if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log -Force }
    try {
        Write-Host "$Label running setup"
        $upgrade = Start-Process -FilePath $setup -ArgumentList ($SetupArgs + @("/DIR=$install", "/LOG=$log")) -PassThru
        Wait-Setup $upgrade $Label
        Write-Host "$Label exit code $($upgrade.ExitCode)"
        if ($upgrade.ExitCode -ne 5) {
            if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ } }
            throw "$Label expected Inno abort exit code 5, got $($upgrade.ExitCode)."
        }
        $logText = Get-Content -LiteralPath $log -Raw
        if ($logText -notmatch "Restoring the previous program files") {
            throw "$Label log did not record the restore."
        }
        Assert-Restored $before
        $window = Wait-MainWindow ([IO.Path]::GetFileNameWithoutExtension($ExpectExe)) (Join-Path $install $ExpectExe)
        if ($window.MainWindowTitle -ne "Shellmason") {
            throw "$Label window title was '$($window.MainWindowTitle)'."
        }
        Stop-Process -Id $window.Id -Force
        Write-Host "$Label restored 0.3.0 and reopened $($window.MainWindowTitle)."
    }
    finally {
        if ($locker -and -not $locker.HasExited) {
            Stop-Process -Id $locker.Id -Force -ErrorAction SilentlyContinue
        }
    }
}

function Copy-SetupToUpdateFolder {
    $folder = Join-Path $env:TEMP ("Shellmason-update-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $folder | Out-Null
    $dest = Join-Path $folder (Split-Path -Leaf $setup)
    Copy-Item -LiteralPath $setup -Destination $dest
    return $dest
}

# The real updater starts the program, then quits it before setup lists processes.
function Stop-AppBeforeSetup {
    $exe = Join-Path $install "PsGuiBuilder.exe"
    Start-Process -FilePath $exe -WorkingDirectory $install | Out-Null
    $opened = Wait-MainWindow "PsGuiBuilder" $exe
    Write-Host "Stopping PsGuiBuilder pid $($opened.Id) before setup starts."
    Stop-Process -Id $opened.Id -Force
    $deadline = (Get-Date).AddSeconds(15)
    do {
        $left = @(Get-Process -Name "PsGuiBuilder" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
        if ($left.Count -eq 0) { return }
        Start-Sleep -Milliseconds 200
    } while ((Get-Date) -lt $deadline)
    throw "PsGuiBuilder.exe was still running when setup was about to start."
}

$oldUpdaterArgs = @("/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/CLOSEAPPLICATIONS")

try {
    Invoke-FailedUpgrade "relaunch-flag" @(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/CLOSEAPPLICATIONS", "/RELAUNCH"
    ) "PsGuiBuilder.exe"

    $exe = Join-Path $install "PsGuiBuilder.exe"
    $shortcut = Join-Path $work "PsGuiBuilder.lnk"
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($shortcut)
    $link.TargetPath = $exe
    $link.WorkingDirectory = $install
    $link.Save()
    Start-Process -FilePath $shortcut | Out-Null
    $fromShortcut = Wait-MainWindow "PsGuiBuilder" $exe
    if ($fromShortcut.MainWindowTitle -ne "Shellmason") {
        throw "Shortcut title was '$($fromShortcut.MainWindowTitle)'."
    }
    Stop-Process -Id $fromShortcut.Id -Force
    Write-Host "Shortcut started PsGuiBuilder."

    # Abort with the 0.3.0 argument list, from the updater's download folder, app already gone.
    Install-030
    Stop-AppBeforeSetup
    $before = @{}
    Get-ChildItem -LiteralPath $install -Recurse -File | ForEach-Object {
        $before[(RelativePath $install $_.FullName)] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
    $late = Select-FileToLock
    $locker = Start-FileLock $late.FullName
    Start-Sleep -Seconds 2
    $log = Join-Path $work "old-updater-abort.log"
    $copied = Copy-SetupToUpdateFolder
    try {
        Write-Host "Aborting from $copied"
        $upgrade = Start-Process -FilePath $copied -ArgumentList ($oldUpdaterArgs + @("/DIR=$install", "/LOG=$log")) -PassThru
        Wait-Setup $upgrade "old-updater-abort"
        if ($upgrade.ExitCode -ne 5) {
            if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ } }
            throw "old-updater-abort expected Inno abort exit code 5, got $($upgrade.ExitCode)."
        }
        $logText = Get-Content -LiteralPath $log -Raw
        if ($logText -notmatch "Restoring the previous program files") {
            throw "old-updater-abort log did not record the restore."
        }
        Assert-Restored $before
        $window = Wait-MainWindow "PsGuiBuilder" $exe
        if ($window.MainWindowTitle -ne "Shellmason") { throw "old-updater-abort title was '$($window.MainWindowTitle)'." }
        Stop-Process -Id $window.Id -Force
        Write-Host "Old updater abort reopened PsGuiBuilder without /RELAUNCH."
    }
    finally {
        if ($locker -and -not $locker.HasExited) {
            Stop-Process -Id $locker.Id -Force -ErrorAction SilentlyContinue
        }
    }

    # Successful silent install from that same download folder, app already gone.
    Install-030
    Stop-AppBeforeSetup
    $log = Join-Path $work "old-updater-success.log"
    $copied = Copy-SetupToUpdateFolder
    Write-Host "Succeeding from $copied"
    $upgrade = Start-Process -FilePath $copied -ArgumentList ($oldUpdaterArgs + @("/DIR=$install", "/LOG=$log")) -PassThru
    Wait-Setup $upgrade "old-updater-success"
    if ($upgrade.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ } }
        throw "old-updater-success expected exit 0, got $($upgrade.ExitCode)."
    }
    $newExe = Join-Path $install "Shellmason.exe"
    if (-not (Test-Path -LiteralPath $newExe)) { throw "Successful upgrade did not install Shellmason.exe." }
    $window = Wait-MainWindow "Shellmason" $newExe
    if ($window.MainWindowTitle -ne "Shellmason") { throw "old-updater-success title was '$($window.MainWindowTitle)'." }
    $extra = @(Get-Process -Name "Shellmason" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $newExe -and $_.Id -ne $window.Id })
    if ($extra.Count -gt 0) { throw "Successful silent upgrade opened more than one Shellmason.exe." }
    Stop-Process -Id $window.Id -Force
    Write-Host "Old updater success opened one Shellmason window without /RELAUNCH."
}
finally {
    Stop-App
    Uninstall-TestApp
}
