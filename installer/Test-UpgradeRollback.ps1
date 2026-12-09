# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# Install the real 0.3.0 release, lock a shared DLL so the new setup fails while
# copying, and require the previous program files to come back. The window title
# has to be Shellmason. A second run copies setup into %TEMP%\Shellmason-update-<guid>,
# uses the 0.3.0 updater arguments, and kills the program before setup starts,
# the way that updater quits. It requires a relaunch after an abort and after success.
# -Case Mismatch rebuilds setup with one bad manifest hash and requires a full restore.

param(
    [ValidateSet("All", "Rollback", "Mismatch")]
    [string] $Case = "All"
)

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
    param([string[]] $ExtraArgs = @())
    if (Test-Path -LiteralPath $install) {
        Uninstall-TestApp
        if (Test-Path -LiteralPath $install) {
            Remove-Item -LiteralPath $install -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    Write-Host "Installing 0.3.0 to $install $($ExtraArgs -join ' ')"
    $old = Start-Process -FilePath $oldSetup -ArgumentList (@(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=$install"
    ) + $ExtraArgs) -PassThru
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
    # A locked coreclr.dll did not stop the copy. The last shared file does.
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

function Invoke-OneBadUpgrade([string] $Label, [string[]] $InstallArgs, [bool] $RequireDesktop) {
    $staleBackup = Join-Path $env:ProgramFiles "Shellmason.upgrade-backup"
    if (Test-Path -LiteralPath $staleBackup) {
        Remove-Item -LiteralPath $staleBackup -Recurse -Force
    }
    Install-030 -ExtraArgs $InstallArgs
    Stop-AppBeforeSetup
    $exe = Join-Path $install "PsGuiBuilder.exe"
    $before = @{}
    Get-ChildItem -LiteralPath $install -Recurse -File | ForEach-Object {
        $before[(RelativePath $install $_.FullName)] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
    $tempRoot = [System.IO.Path]::GetTempPath()
    $tempBefore = @(Get-ChildItem -LiteralPath $tempRoot -Directory -Filter "is-*.tmp" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    $log = Join-Path $work "$Label.log"
    $copied = Copy-SetupToUpdateFolder
    Write-Host "$Label running $copied"
    $upgrade = Start-Process -FilePath $copied -ArgumentList ($oldUpdaterArgs + @("/DIR=$install", "/LOG=$log")) -PassThru
    Wait-Setup $upgrade $Label
    Write-Host "$Label exit code $($upgrade.ExitCode)"
    if ($upgrade.ExitCode -ne 5) {
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ } }
        throw "$Label expected exit 5, got $($upgrade.ExitCode)."
    }
    $logText = Get-Content -LiteralPath $log -Raw
    if ($logText -notmatch "The installed files are left as that previous version") {
        throw "$Label log did not record the restored-version notice."
    }
    if ($logText -match "Removing the leftover upgrade backup") {
        throw "$Label discarded a backup."
    }
    $backup = Join-Path $env:ProgramFiles "Shellmason.upgrade-backup\BACKUP.COMPLETE"
    if (-not (Test-Path -LiteralPath $backup)) { throw "$Label backup marker is gone." }
    Assert-Restored $before
    $unins = Join-Path $install "unins000.exe"
    if (-not $before.ContainsKey("unins000.dat") -or -not $before.ContainsKey("unins000.exe")) {
        throw "0.3.0 did not have unins000.dat and unins000.exe to compare."
    }
    Write-Host "$Label unins000.dat and unins000.exe match the 0.3.0 copies."
    $shell = New-Object -ComObject WScript.Shell
    $lnk = Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs\Shellmason\Shellmason.lnk"
    if (-not (Test-Path -LiteralPath $lnk)) { throw "$Label Start menu shortcut is missing." }
    $target = $shell.CreateShortcut($lnk).TargetPath
    if ($target -ne $exe) { throw "$Label Start menu shortcut target '$target' is not $exe." }
    Write-Host "$Label shortcut target $target"
    $desktopDirs = @(
        [Environment]::GetFolderPath("Desktop"),
        (Join-Path $env:Public "Desktop")
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
    $installPrefix = $install.TrimEnd('\') + '\'
    $desktopHits = New-Object System.Collections.Generic.List[string]
    foreach ($dir in $desktopDirs) {
        foreach ($item in @(Get-ChildItem -LiteralPath $dir -Filter "*.lnk" -File -ErrorAction SilentlyContinue)) {
            $deskTarget = $shell.CreateShortcut($item.FullName).TargetPath
            $underInstall = $deskTarget.StartsWith($installPrefix, [System.StringComparison]::OrdinalIgnoreCase)
            $named = ($item.Name -eq "Shellmason.lnk") -or ($item.Name -eq "PsGuiBuilder.lnk")
            if (-not $underInstall -and -not $named) { continue }
            if ($deskTarget -ne $exe) { throw "$Label desktop shortcut $($item.FullName) target '$deskTarget' is not $exe." }
            $desktopHits.Add($item.FullName)
            Write-Host "$Label desktop shortcut $($item.FullName) -> $deskTarget"
        }
    }
    $publicDesktop = Join-Path $env:Public "Desktop\Shellmason.lnk"
    if ($RequireDesktop) {
        if (-not (Test-Path -LiteralPath $publicDesktop)) { throw "$Label did not find the 0.3.0 desktop shortcut at $publicDesktop." }
        $publicTarget = $shell.CreateShortcut($publicDesktop).TargetPath
        if ($publicTarget -ne $exe) { throw "$Label desktop shortcut target '$publicTarget' is not $exe." }
        Write-Host "$Label required desktop shortcut $publicDesktop -> $publicTarget"
    }
    elseif ($desktopHits.Count -eq 0) {
        Write-Host "$Label no desktop shortcut was created, and none is left pointing at the install folder."
    }
    $display = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{E4B7C2A1-9F30-4D6E-8A12-5C7B9E0D3F48}_is1").DisplayVersion
    if ($display -ne "0.3.0") { throw "$Label DisplayVersion was '$display'." }
    $tempAfter = @(Get-ChildItem -LiteralPath $tempRoot -Directory -Filter "is-*.tmp" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    $left = @($tempAfter | Where-Object { $tempBefore -notcontains $_ })
    if ($left.Count -gt 0) { throw "$Label leftover setup temp folder: $($left -join ', ')" }
    $window = Wait-MainWindow "PsGuiBuilder" $exe
    if ($window.MainWindowTitle -ne "Shellmason") { throw "$Label title was '$($window.MainWindowTitle)'." }
    Stop-Process -Id $window.Id -Force
    Write-Host "$Label restored 0.3.0, kept the backup, and relaunched PsGuiBuilder."
    if (-not (Test-Path -LiteralPath $unins)) { throw "$Label restored unins000.exe is missing." }
    $removed = Start-Process -FilePath $unins -ArgumentList @("/VERYSILENT", "/NORESTART") -PassThru
    Wait-Setup $removed "$Label uninstall"
    if ($removed.ExitCode -ne 0) { throw "$Label restored uninstaller exited $($removed.ExitCode)." }
    foreach ($name in @("PsGuiBuilder.exe", "Shellmason.exe")) {
        $leftBehind = Join-Path $install $name
        if (Test-Path -LiteralPath $leftBehind) { throw "$Label uninstall left $leftBehind." }
    }
    $deadline = (Get-Date).AddSeconds(15)
    do {
        $still = @(
            foreach ($name in @("unins000.exe", "unins000.dat", "unins000.msg")) {
                $path = Join-Path $install $name
                if (Test-Path -LiteralPath $path) { $path }
            }
        )
        $extra = @()
        if (Test-Path -LiteralPath $install) {
            $extra = @(Get-ChildItem -LiteralPath $install -Filter "unins000.*" -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        }
        $still = @($still + $extra | Select-Object -Unique)
        if ($still.Count -eq 0) { break }
        Start-Sleep -Seconds 1
    } while ((Get-Date) -lt $deadline)
    if ($still.Count -gt 0) { throw "$Label uninstall left $($still -join ', ')." }
    $arpRoots = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
    )
    foreach ($arpRoot in $arpRoots) {
        if (-not (Test-Path -LiteralPath $arpRoot)) { continue }
        foreach ($item in @(Get-ChildItem -LiteralPath $arpRoot -ErrorAction SilentlyContinue)) {
            $props = Get-ItemProperty -LiteralPath $item.PSPath
            $name = [string]$props.DisplayName
            $idMatch = $item.PSChildName -like "*E4B7C2A1-9F30-4D6E-8A12-5C7B9E0D3F48*"
            $nameMatch = ($name -eq "Shellmason") -or ($name -like "Shellmason *") -or ($name -eq "PsGuiBuilder") -or ($name -like "PsGuiBuilder *")
            if ($idMatch -or $nameMatch) {
                throw "$Label ARP uninstall key remains: $($item.PSChildName) DisplayName=$name"
            }
        }
    }
    Write-Host "$Label uninstaller removed the restored 0.3.0 files, its unins000 files, and the ARP key."
}

function Invoke-BadManifest {
    $manifest = Join-Path $PSScriptRoot "InstallManifest.txt"
    $publishManifest = Join-Path $root "artifacts\publish\InstallManifest.txt"
    if (-not (Test-Path -LiteralPath $manifest)) { throw "InstallManifest.txt was not written." }
    $savedManifest = [System.IO.File]::ReadAllBytes($manifest)
    $savedSetup = Join-Path $work "good-setup.exe"
    $savedSum = Join-Path $work "good-setup.sha256"
    Copy-Item -LiteralPath $setup -Destination $savedSetup -Force
    Copy-Item -LiteralPath "$setup.sha256" -Destination $savedSum -Force
    $iscc = Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"
    if (-not (Test-Path -LiteralPath $iscc)) {
        $iscc = Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe"
    }
    if (-not (Test-Path -LiteralPath $iscc)) { throw "ISCC.exe was not found." }
    try {
        $text = [System.IO.File]::ReadAllText($manifest)
        if ($text.Length -lt 2 -or $text[0] -notmatch '[0-9a-f]') { throw "Manifest does not start with a hash." }
        $flipped = $(if ($text[0] -eq '0') { '1' } else { '0' })
        $bad = $flipped + $text.Substring(1)
        $utf8 = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::WriteAllText($manifest, $bad, $utf8)
        Copy-Item -LiteralPath $manifest -Destination $publishManifest -Force
        $publishIss = ((Resolve-Path (Join-Path $root "artifacts\publish")).Path).Replace('\', '/')
        $rootIss = ("$root").Replace('\', '/')
        & $iscc "/DAppVersion=$version" "/DPublishDir=$publishIss" "/DRepoRoot=$rootIss" (Join-Path $PSScriptRoot "Shellmason.iss")
        if ($LASTEXITCODE -ne 0) { throw "Could not rebuild setup with a bad manifest." }
        $badDir = Join-Path $root "artifacts\bad-manifest"
        New-Item -ItemType Directory -Force -Path $badDir | Out-Null
        $badExe = Join-Path $badDir "Shellmason-Setup-$version-BADMANIFEST-TEST.exe"
        Copy-Item -LiteralPath $setup -Destination $badExe -Force
        $badHash = (Get-FileHash -LiteralPath $badExe -Algorithm SHA256).Hash.ToLowerInvariant()
        $badLeaf = Split-Path -Leaf $badExe
        $utf8Sum = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::WriteAllText("$badExe.sha256", "$badHash  $badLeaf$([Environment]::NewLine)", $utf8Sum)
        Write-Host "Saved bad-manifest test installer $badHash"

        Invoke-OneBadUpgrade "bad-manifest" @() $false
        Invoke-OneBadUpgrade "bad-manifest-desktop" @("/TASKS=desktopicon") $true
    }
    finally {
        [System.IO.File]::WriteAllBytes($manifest, $savedManifest)
        if (Test-Path -LiteralPath $publishManifest) {
            Copy-Item -LiteralPath $manifest -Destination $publishManifest -Force
        }
        if (Test-Path -LiteralPath $savedSetup) {
            Copy-Item -LiteralPath $savedSetup -Destination $setup -Force
            Copy-Item -LiteralPath $savedSum -Destination "$setup.sha256" -Force
        }
    }
}

$oldUpdaterArgs = @("/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/CLOSEAPPLICATIONS")

try {
    if ($Case -ne "Mismatch") {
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
    if (-not (Test-Path -LiteralPath $newExe)) {
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Select-Object -Last 120 | ForEach-Object { Write-Host $_ } }
        throw "Successful upgrade did not install Shellmason.exe."
    }
    $window = Wait-MainWindow "Shellmason" $newExe
    if ($window.MainWindowTitle -ne "Shellmason") { throw "old-updater-success title was '$($window.MainWindowTitle)'." }
    $extra = @(Get-Process -Name "Shellmason" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $newExe -and $_.Id -ne $window.Id })
    if ($extra.Count -gt 0) { throw "Successful silent upgrade opened more than one Shellmason.exe." }
    Stop-Process -Id $window.Id -Force
    Write-Host "Old updater success opened one Shellmason window without /RELAUNCH."

    # Locked runtime DLLs. Record whether Restart Manager killed the locker.
    # The tree must be a full new install or a full 0.3.0 restore, never a mix.
    Install-030
    $exe = Join-Path $install "PsGuiBuilder.exe"
    $before = @{}
    Get-ChildItem -LiteralPath $install -Recurse -File | ForEach-Object {
        $before[(RelativePath $install $_.FullName)] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
    $runtimeNames = @("coreclr.dll", "hostfxr.dll", "System.Private.CoreLib.dll")
    $lockers = @()
    foreach ($name in $runtimeNames) {
        $found = Get-ChildItem -LiteralPath $install -Recurse -File -Filter $name | Select-Object -First 1
        if ($null -eq $found) { throw "0.3.0 is missing $name." }
        $proc = Start-FileLock $found.FullName
        $lockers += [pscustomobject]@{ Name = $name; Process = $proc; Path = $found.FullName }
        Write-Host "runtime-dll-lock holding $name as pid $($proc.Id)"
    }
    Start-Sleep -Seconds 2
    $log = Join-Path $work "runtime-dll-lock.log"
    if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log -Force }
    try {
        $upgrade = Start-Process -FilePath $setup -ArgumentList ($oldUpdaterArgs + @("/DIR=$install", "/LOG=$log")) -PassThru
        Wait-Setup $upgrade "runtime-dll-lock"
        Write-Host "runtime-dll-lock exit code $($upgrade.ExitCode)"
        foreach ($item in $lockers) {
            $item.Process.Refresh()
            if ($item.Process.HasExited) {
                Write-Host "runtime-dll-lock $($item.Name) locker pid $($item.Process.Id) was killed (exit $($item.Process.ExitCode))"
            }
            else {
                Write-Host "runtime-dll-lock $($item.Name) locker pid $($item.Process.Id) was still running"
            }
        }
        foreach ($needle in @("Skipping", "in use", "Restoring")) {
            $hits = @(Select-String -LiteralPath $log -Pattern $needle -SimpleMatch -ErrorAction SilentlyContinue)
            Write-Host "runtime-dll-lock setup.log '$needle' lines: $($hits.Count)"
            $hits | Select-Object -First 20 | ForEach-Object { Write-Host $_.Line.Trim() }
        }
        $manifest = Join-Path $PSScriptRoot "InstallManifest.txt"
        if (-not (Test-Path -LiteralPath $manifest)) { throw "InstallManifest.txt was not written." }
        $newOk = $true
        foreach ($line in @(Get-Content -LiteralPath $manifest)) {
            if ($line -notmatch '^([0-9a-f]{64})  (.+)$') { continue }
            $path = Join-Path $install ($Matches[2] -replace '/', '\')
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $newOk = $false; break }
            $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($hash -ne $Matches[1]) { $newOk = $false; break }
        }
        $manifestCopy = Join-Path $install "InstallManifest.txt"
        if ($newOk -and (Test-Path -LiteralPath $manifestCopy)) {
            $installedHash = (Get-FileHash -LiteralPath $manifestCopy -Algorithm SHA256).Hash
            $shippedHash = (Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash
            if ($installedHash -ne $shippedHash) { $newOk = $false }
        }
        else { $newOk = $false }
        $oldOk = -not (Test-Path -LiteralPath (Join-Path $install "Shellmason.exe"))
        if ($oldOk) {
            foreach ($rel in $before.Keys) {
                $path = Join-Path $install $rel
                if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $oldOk = $false; break }
                $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
                if ($hash -ne $before[$rel]) { $oldOk = $false; break }
            }
        }
        if ($newOk -and -not $oldOk) {
            Write-Host "runtime-dll-lock end state: full new install matching the manifest"
        }
        elseif ($oldOk -and -not $newOk) {
            Write-Host "runtime-dll-lock end state: full restore of 0.3.0"
        }
        else {
            throw "runtime-dll-lock left a mixed install. exit code $($upgrade.ExitCode)."
        }
    }
    finally {
        foreach ($item in $lockers) {
            if ($item.Process -and -not $item.Process.HasExited) {
                Stop-Process -Id $item.Process.Id -Force -ErrorAction SilentlyContinue
            }
        }
    }
    }
    if ($Case -ne "Rollback") {
        Invoke-BadManifest
    }
}
finally {
    Stop-App
    Uninstall-TestApp
}
