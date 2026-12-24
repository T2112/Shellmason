# Personal project by Thomas Schueler.
# Developed on personal time using personal equipment.
# Not related to any employment.
#
# Install the 0.5.3 baseline, lock a shared DLL so the new setup fails while
# copying, and require the previous program files to come back. The window title
# has to be Shellmason. A second run copies setup into %TEMP%\Shellmason-update-<guid>,
# uses the older updater arguments, and kills the program before setup starts,
# the way that updater quits. It requires a relaunch after an abort and after success.
# -Case Mismatch rebuilds setup with one bad manifest hash into artifacts/bad-manifest
# and requires a full restore. The real setup file is not overwritten.
# SHELLMASON_NO_UPDATE_CHECK=1 and --no-update-check keep a relaunched copy from
# installing a published release over the baseline.

param(
    [ValidateSet("All", "Rollback", "Mismatch")]
    [string] $Case = "All"
)

$ErrorActionPreference = "Stop"
$env:SHELLMASON_NO_UPDATE_CHECK = "1"

$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$version = (Get-Content (Join-Path $root "VERSION") -Raw).Trim()
$setup = Join-Path $root "artifacts\Shellmason-Setup-$version.exe"
if (-not (Test-Path -LiteralPath $setup)) {
    throw "Installer was not found at $setup."
}

$work = Join-Path $env:RUNNER_TEMP "shellmason-rollback"
$install = Join-Path $work "app"
$baselineVersion = "0.5.3"
$baselineSetup = Join-Path $work "Shellmason-Setup-$baselineVersion.exe"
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

function Install-Baseline {
    param([string[]] $ExtraArgs = @())
    if (Test-Path -LiteralPath $install) {
        Uninstall-TestApp
        if (Test-Path -LiteralPath $install) {
            Remove-Item -LiteralPath $install -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    Write-Host "Installing $baselineVersion to $install $($ExtraArgs -join ' ')"
    $old = Start-Process -FilePath $baselineSetup -ArgumentList (@(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=$install"
    ) + $ExtraArgs) -PassThru
    Wait-Setup $old "$baselineVersion setup"
    if ($old.ExitCode -ne 0) { throw "$baselineVersion setup exited $($old.ExitCode)." }
    $exe = Join-Path $install "Shellmason.exe"
    if (-not (Test-Path -LiteralPath $exe)) { throw "$baselineVersion did not install Shellmason.exe." }
}

function Get-InstallFiles {
    $files = New-Object System.Collections.Generic.List[string]
    $pending = New-Object System.Collections.Generic.Stack[string]
    $pending.Push($install)
    while ($pending.Count -gt 0) {
        $dir = $pending.Pop()
        foreach ($entry in [System.IO.Directory]::EnumerateFileSystemEntries($dir)) {
            $attrs = [System.IO.File]::GetAttributes($entry)
            if ($attrs -band [System.IO.FileAttributes]::ReparsePoint) { continue }
            if ($attrs -band [System.IO.FileAttributes]::Directory) { $pending.Push($entry) }
            else { $files.Add($entry) }
        }
    }
    return $files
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
    $pending = New-Object System.Collections.Generic.Stack[string]
    $pending.Push($install)
    while ($pending.Count -gt 0) {
        $dir = $pending.Pop()
        foreach ($entry in [System.IO.Directory]::EnumerateFileSystemEntries($dir)) {
            $attrs = [System.IO.File]::GetAttributes($entry)
            if ($attrs -band [System.IO.FileAttributes]::ReparsePoint) { continue }
            if ($attrs -band [System.IO.FileAttributes]::Directory) {
                $pending.Push($entry)
                continue
            }
            $rel = RelativePath $install $entry
            if (-not $Before.ContainsKey($rel)) { $missing.Add("$rel was not in the restored version") }
        }
    }
    if ($missing.Count -gt 0) {
        throw "The previous install was not restored:`n$($missing -join "`n")"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $install "Shellmason.exe"))) {
        throw "Shellmason.exe was not put back after the failed upgrade."
    }
    if (Test-Path -LiteralPath (Join-Path $install "PsGuiBuilder.exe")) {
        throw "PsGuiBuilder.exe was left behind after the failed upgrade."
    }
}

function Assert-BackupGone([string] $Label) {
    $backup = Join-Path $env:ProgramFiles "Shellmason.upgrade-backup"
    if (Test-Path -LiteralPath $backup) {
        throw "$Label left the upgrade backup at $backup."
    }
}

function Assert-SetupLog([string] $Label, [string] $InnoLog) {
    $logText = ""
    if (Test-Path -LiteralPath $InnoLog) { $logText = Get-Content -LiteralPath $InnoLog -Raw }
    $logs = Join-Path $env:ProgramData "Shellmason\logs"
    $written = @()
    if (Test-Path -LiteralPath $logs) {
        $written = @(Get-ChildItem -LiteralPath $logs -Filter "setup-*.log" -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending)
    }
    if ($written.Count -lt 1) {
        throw "$Label did not write a setup log under $logs."
    }
    $stable = $written[0].FullName
    $stableText = Get-Content -LiteralPath $stable -Raw
    if ([string]::IsNullOrWhiteSpace($stableText)) { throw "$Label setup log $stable is empty." }
    if ($logText -and ($logText -notlike "*$stable*")) {
        throw "$Label Inno log did not name the setup log $stable."
    }
    Write-Host "$Label setup log $stable"
    return $stableText
}

function Select-FileToLock {
    $publish = Join-Path $root "artifacts\publish"
    $shared = @(Get-InstallFiles | Where-Object {
        $rel = RelativePath $install $_
        Test-Path -LiteralPath (Join-Path $publish $rel)
    })
    if ($shared.Count -eq 0) { throw "No file from $baselineVersion is also in the new publish folder." }
    # A locked coreclr.dll did not stop the copy. The last shared file does.
    $picked = $shared | Sort-Object { [IO.Path]::GetFileName($_) } | Select-Object -Last 1
    return [pscustomobject]@{ Name = [IO.Path]::GetFileName($picked); FullName = $picked }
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

if ($version -eq $baselineVersion) {
    Copy-Item -LiteralPath $setup -Destination $baselineSetup -Force
    Write-Host "Baseline $baselineVersion is the setup built by this run."
}
else {
    Write-Host "Downloading Shellmason $baselineVersion"
    Invoke-WebRequest -Uri "https://github.com/T2112/Shellmason/releases/download/v$baselineVersion/Shellmason-Setup-$baselineVersion.exe" -OutFile $baselineSetup
}

function Add-JunctionAndUserFile([string] $Label) {
    $outside = Join-Path $work "$Label-outside"
    if (Test-Path -LiteralPath $outside) { Remove-Item -LiteralPath $outside -Recurse -Force }
    New-Item -ItemType Directory -Path $outside | Out-Null
    $sentinel = Join-Path $outside "mscordaccore_junction_sentinel.dll"
    Set-Content -LiteralPath $sentinel -Value "sentinel-$Label" -Encoding ascii
    $junction = Join-Path $install "outside-link"
    if (Test-Path -LiteralPath $junction) { cmd.exe /c "rmdir `"$junction`"" | Out-Null }
    cmd.exe /c "mklink /J `"$junction`" `"$outside`"" | Out-Null
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $junction)) {
        throw "$Label could not create a junction at $junction."
    }
    $userFile = Join-Path $install "user-added-keep.txt"
    Set-Content -LiteralPath $userFile -Value "keep-$Label" -Encoding ascii
    return [pscustomobject]@{ Sentinel = $sentinel; UserFile = $userFile; Junction = $junction }
}

function Assert-JunctionAndUserFile($Planted, [string] $Label) {
    if (-not (Test-Path -LiteralPath $Planted.Sentinel)) {
        throw "$Label deleted the sentinel outside the install folder."
    }
    $text = (Get-Content -LiteralPath $Planted.Sentinel -Raw).Trim()
    if ($text -ne "sentinel-$Label") { throw "$Label changed the sentinel outside the install folder." }
    if (-not (Test-Path -LiteralPath $Planted.UserFile)) {
        throw "$Label deleted the user-added file."
    }
    $userText = (Get-Content -LiteralPath $Planted.UserFile -Raw).Trim()
    if ($userText -ne "keep-$Label") { throw "$Label changed the user-added file." }
    Write-Host "$Label kept the user file and the junction sentinel."
}

function Invoke-CleanupJunctionCase {
    $rootCase = Join-Path $work "cleanup-junction"
    if (Test-Path -LiteralPath $rootCase) { Remove-Item -LiteralPath $rootCase -Recurse -Force }
    $app = Join-Path $rootCase "app"
    $backup = Join-Path $rootCase "backup"
    $outside = Join-Path $rootCase "outside"
    New-Item -ItemType Directory -Path $app, $backup, $outside | Out-Null
    $sentinel = Join-Path $outside "mscordaccore_junction_sentinel.dll"
    Set-Content -LiteralPath $sentinel -Value "sentinel-direct" -Encoding ascii
    $junction = Join-Path $app "outside-link"
    cmd.exe /c "mklink /J `"$junction`" `"$outside`"" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "cleanup-junction could not create the junction." }
    Set-Content -LiteralPath (Join-Path $app "user-added-keep.txt") -Value "keep-direct" -Encoding ascii
    Set-Content -LiteralPath (Join-Path $app "Shellmason.dll") -Value "failed-install" -Encoding ascii
    Set-Content -LiteralPath (Join-Path $backup "Shellmason.exe") -Value "restored" -Encoding ascii
    $manifest = Join-Path $rootCase "InstallManifest.txt"
    $utf8 = New-Object System.Text.UTF8Encoding $false
    # The sentinel path is in the manifest so a walk that follows the junction would delete it.
    $manifestText = ("0" * 64) + "  Shellmason.exe`r`n" + ("1" * 64) + "  Shellmason.dll`r`n" +
        ("2" * 64) + "  outside-link\mscordaccore_junction_sentinel.dll`r`n"
    [System.IO.File]::WriteAllText($manifest, $manifestText, $utf8)
    $script = Join-Path $PSScriptRoot "Remove-FilesNotInBackup.ps1"
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $script -AppDir $app -BackupFiles $backup -ManifestPath $manifest
    if ($LASTEXITCODE -ne 0) { throw "cleanup-junction script exited $LASTEXITCODE." }
    if (Test-Path -LiteralPath (Join-Path $app "Shellmason.dll")) {
        throw "cleanup-junction left a failed-install file that is not in the backup."
    }
    if (-not (Test-Path -LiteralPath (Join-Path $app "user-added-keep.txt"))) {
        throw "cleanup-junction deleted the user-added file."
    }
    if (-not (Test-Path -LiteralPath $sentinel)) {
        throw "cleanup-junction deleted the sentinel through the junction."
    }
    Write-Host "cleanup-junction kept the user file and the sentinel, and removed the failed-install file."

    $driveLog = & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $script -AppDir "C:\" -BackupFiles $backup -ManifestPath $manifest 2>&1
    if ($LASTEXITCODE -eq 0) { throw "cleanup-junction accepted a drive root as the install folder." }
    if (($driveLog | Out-String) -notmatch "drive root") { throw "cleanup-junction did not refuse the drive root." }

    $ancestor = Join-Path $rootCase "ancestor-link"
    cmd.exe /c "mklink /J `"$ancestor`" `"$rootCase`"" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "cleanup-junction could not create the ancestor junction." }
    $nested = Join-Path $ancestor "app"
    $ancestorLog = & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $script -AppDir $nested -BackupFiles $backup -ManifestPath $manifest 2>&1
    if ($LASTEXITCODE -eq 0) { throw "cleanup-junction accepted an install folder under a junction." }
    if (($ancestorLog | Out-String) -notmatch "ancestor") { throw "cleanup-junction did not refuse the ancestor junction." }
    Write-Host "cleanup-junction refused a drive root and an ancestor junction."
}

function Get-ManifestRelativePath {
    $manifest = Join-Path $PSScriptRoot "InstallManifest.txt"
    foreach ($line in @(Get-Content -LiteralPath $manifest)) {
        if ($line -match '^[0-9a-f]{64}  (.+)$') {
            $rel = $Matches[1] -replace '/', '\'
            if ($rel -like "*.json") { return $rel }
        }
    }
    throw "Install manifest has no json file to lock."
}

function Start-LockWhenPresent([string] $Path) {
    $lockScript = Join-Path $work "hold-when-present.ps1"
    Set-Content -LiteralPath $lockScript -Encoding ascii -Value @'
param([string] $LockedPath)
$deadline = (Get-Date).AddSeconds(180)
while (-not (Test-Path -LiteralPath $LockedPath)) {
    if ((Get-Date) -gt $deadline) { exit 2 }
    Start-Sleep -Milliseconds 50
}
# FileShare.Read lets cleanup read the file. Windows still refuses to delete it.
$stream = [System.IO.File]::Open($LockedPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
try { Start-Sleep -Seconds 180 } finally { $stream.Dispose() }
'@
    return Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoProfile", "-File", $lockScript, "-LockedPath", $Path) -PassThru -WindowStyle Hidden
}

function New-BadManifestSetup {
    $manifest = Join-Path $PSScriptRoot "InstallManifest.txt"
    $publishManifest = Join-Path $root "artifacts\publish\InstallManifest.txt"
    $savedManifest = [System.IO.File]::ReadAllBytes($manifest)
    $setupHash = (Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash
    $iscc = Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"
    if (-not (Test-Path -LiteralPath $iscc)) {
        $iscc = Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe"
    }
    if (-not (Test-Path -LiteralPath $iscc)) { throw "ISCC.exe was not found." }
    $badDir = Join-Path $root "artifacts\bad-manifest"
    New-Item -ItemType Directory -Force -Path $badDir | Out-Null
    $badLeaf = "Shellmason-Setup-$version-BADMANIFEST-TEST"
    $badExe = Join-Path $badDir "$badLeaf.exe"
    try {
        $text = [System.IO.File]::ReadAllText($manifest)
        $flipped = $(if ($text[0] -eq '0') { '1' } else { '0' })
        $utf8 = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::WriteAllText($manifest, $flipped + $text.Substring(1), $utf8)
        Copy-Item -LiteralPath $manifest -Destination $publishManifest -Force
        $publishIss = ((Resolve-Path (Join-Path $root "artifacts\publish")).Path).Replace('\', '/')
        $rootIss = ("$root").Replace('\', '/')
        $badDirIss = ((Resolve-Path $badDir).Path).Replace('\', '/')
        & $iscc "/DAppVersion=$version" "/DPublishDir=$publishIss" "/DRepoRoot=$rootIss" "/O$badDirIss" "/F$badLeaf" (Join-Path $PSScriptRoot "Shellmason.iss") | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "Could not rebuild setup with a bad manifest." }
        if ((Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash -ne $setupHash) {
            throw "The bad-manifest build changed the real setup."
        }
        if (-not (Test-Path -LiteralPath $badExe)) { throw "Bad-manifest setup was not written to $badExe." }
        return $badExe
    }
    finally {
        [System.IO.File]::WriteAllBytes($manifest, $savedManifest)
        if (Test-Path -LiteralPath $publishManifest) {
            Copy-Item -LiteralPath $manifest -Destination $publishManifest -Force
        }
    }
}

function Get-InstallHashes {
    $hashes = @{}
    Get-InstallFiles | ForEach-Object {
        $hashes[(RelativePath $install $_)] = (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash
    }
    return $hashes
}

function Assert-InstallUnchanged($Before, [string] $Label) {
    foreach ($rel in $Before.Keys) {
        $path = Join-Path $install $rel
        if (-not (Test-Path -LiteralPath $path)) { throw "$Label removed $rel." }
        $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        if ($hash -ne $Before[$rel]) { throw "$Label changed $rel." }
    }
}

function Get-ShellmasonDropFiles {
    $logs = Join-Path $env:ProgramData "Shellmason\logs"
    $found = New-Object System.Collections.Generic.List[string]
    foreach ($root in @($env:PUBLIC, $env:ProgramData)) {
        if (-not $root -or -not (Test-Path -LiteralPath $root)) { continue }
        foreach ($item in @(Get-ChildItem -LiteralPath $root -Filter "shellmason-*" -File -Recurse -Force -ErrorAction SilentlyContinue)) {
            if ($item.FullName.StartsWith($logs + '\', [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            $found.Add($item.FullName)
        }
    }
    return @($found)
}

$dropFilesBefore = @(Get-ShellmasonDropFiles)

function Assert-NoHandoffFiles([string] $Label) {
    $now = @(Get-ShellmasonDropFiles)
    $created = @($now | Where-Object { $dropFilesBefore -notcontains $_ })
    if ($created.Count -gt 0) {
        throw "$Label found a shellmason file created during the run: $($created[0])"
    }
}

function Invoke-CleanupFailure {
    Install-Baseline
    Assert-NoHandoffFiles "cleanup-failure-before"
    $rel = Get-ManifestRelativePath
    $target = Join-Path $install $rel
    if (-not (Test-Path -LiteralPath $target)) { throw "cleanup-failure baseline is missing $rel." }
    $before = Get-InstallHashes
    $backup = Join-Path $env:ProgramFiles "Shellmason.upgrade-backup"
    if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
    $files = Join-Path $backup "files"
    New-Item -ItemType Directory -Force -Path $files | Out-Null
    $nativeErrors = $PSNativeCommandUseErrorActionPreference
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        & robocopy.exe $install $files /E /COPY:DAT /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
        $copyCode = $LASTEXITCODE
    }
    finally {
        $PSNativeCommandUseErrorActionPreference = $nativeErrors
    }
    if ($copyCode -ge 8) { throw "cleanup-failure could not copy the baseline into the leftover backup." }
    Remove-Item -LiteralPath (Join-Path $files $rel) -Force
    Set-Content -LiteralPath (Join-Path $backup "BACKUP.COMPLETE") -Value $baselineVersion -Encoding ascii
    $guard = Join-Path $PSScriptRoot "Protect-UpgradeBackup.ps1"
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $guard -Mode Lock -Path $backup
    if ($LASTEXITCODE -ne 0) { throw "cleanup-failure could not lock the leftover backup." }
    $locker = Start-Process -FilePath "powershell.exe" -ArgumentList @(
        "-NoProfile", "-Command",
        "`$s = [IO.File]::Open('$($target.Replace('\','\\'))', 'Open', 'Read', 'Read'); Start-Sleep -Seconds 180; `$s.Dispose()"
    ) -PassThru -WindowStyle Hidden
    Start-Sleep -Seconds 1
    $log = Join-Path $work "cleanup-failure.log"
    try {
        $upgrade = Start-Process -FilePath $setup -ArgumentList (@(
            "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=$install", "/LOG=$log"
        )) -PassThru
        Wait-Setup $upgrade "cleanup-failure"
        Write-Host "cleanup-failure exit code $($upgrade.ExitCode)"
        if (-not (Test-Path -LiteralPath $log)) { throw "cleanup-failure did not write $log." }
        $logText = Get-Content -LiteralPath $log -Raw
        if ($logText -notmatch "restored-file cleanup failed") {
            Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ }
            throw "cleanup-failure log did not record the cleanup failure."
        }
        if ($logText -match "put back") {
            throw "cleanup-failure said the previous files were put back."
        }
        if ($upgrade.ExitCode -ne 7) {
            Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ }
            throw "cleanup-failure expected exit 7, got $($upgrade.ExitCode)."
        }
        if ($logText -notlike "*$backup*") {
            throw "cleanup-failure notice did not name the backup at $backup."
        }
        if (-not (Test-Path -LiteralPath (Join-Path $backup "BACKUP.COMPLETE"))) {
            throw "cleanup-failure deleted the upgrade backup."
        }
        Assert-InstallUnchanged $before "cleanup-failure"
        Assert-NoHandoffFiles "cleanup-failure"
        Write-Host "cleanup-failure kept $backup, left the install unchanged, and exited 7."
    }
    finally {
        if ($locker -and -not $locker.HasExited) {
            Stop-Process -Id $locker.Id -Force -ErrorAction SilentlyContinue
        }
    }
    $retryLog = Join-Path $work "cleanup-failure-retry.log"
    $retry = Start-Process -FilePath $setup -ArgumentList (@(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=$install", "/LOG=$retryLog"
    )) -PassThru
    Wait-Setup $retry "cleanup-failure-retry"
    if ($retry.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $retryLog) { Get-Content -LiteralPath $retryLog | Select-Object -Last 80 | ForEach-Object { Write-Host $_ } }
        throw "cleanup-failure retry expected exit 0, got $($retry.ExitCode)."
    }
    if (-not (Test-Path -LiteralPath (Join-Path $install "Shellmason.exe"))) {
        throw "cleanup-failure retry did not leave Shellmason.exe."
    }
    Assert-BackupGone "cleanup-failure-retry"
    Write-Host "cleanup-failure retry succeeded after the lock was released."
    Uninstall-TestApp
}

function Invoke-PostInstallCleanupFailure {
    Install-Baseline
    $late = Select-FileToLock
    $rel = RelativePath $install $late.FullName
    $backup = Join-Path $env:ProgramFiles "Shellmason.upgrade-backup"
    $backupFile = Join-Path $backup "files\$rel"
    $marker = Join-Path $backup "BACKUP.COMPLETE"
    $log = Join-Path $work "postinstall-cleanup-failure.log"
    $upgrade = Start-Process -FilePath $setup -ArgumentList (@(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=$install", "/LOG=$log"
    )) -PassThru
    $deadline = (Get-Date).AddSeconds(120)
    while (-not (Test-Path -LiteralPath $marker)) {
        if ($upgrade.HasExited) { throw "postinstall-cleanup-failure setup exited before the backup was marked complete." }
        if ((Get-Date) -gt $deadline) { throw "postinstall-cleanup-failure backup was not marked complete." }
        Start-Sleep -Milliseconds 50
    }
    if (-not (Test-Path -LiteralPath $backupFile)) { throw "postinstall-cleanup-failure backup is missing $rel." }
    Remove-Item -LiteralPath $backupFile -Force
    $locker = Start-FileLock $late.FullName
    Start-Sleep -Seconds 1
    try {
        Wait-Setup $upgrade "postinstall-cleanup-failure"
        Write-Host "postinstall-cleanup-failure exit code $($upgrade.ExitCode)"
        if (-not (Test-Path -LiteralPath $log)) { throw "postinstall-cleanup-failure did not write $log." }
        $logText = Get-Content -LiteralPath $log -Raw
        if ($logText -notmatch "restored-file cleanup failed") {
            Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ }
            throw "postinstall-cleanup-failure log did not record the cleanup failure."
        }
        if ($logText -notmatch "Installation did not finish") {
            throw "postinstall-cleanup-failure did not restore after the copy stopped."
        }
        if ($upgrade.ExitCode -ne 5) {
            Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ }
            throw "postinstall-cleanup-failure expected exit 5, got $($upgrade.ExitCode)."
        }
        if ($logText -notlike "*$backup*") {
            throw "postinstall-cleanup-failure notice did not name the backup at $backup."
        }
        if (-not (Test-Path -LiteralPath $marker)) {
            throw "postinstall-cleanup-failure deleted the upgrade backup."
        }
        if (-not (Test-Path -LiteralPath (Join-Path $install "Shellmason.exe"))) {
            throw "postinstall-cleanup-failure did not leave a recoverable install."
        }
        $null = Assert-SetupLog "postinstall-cleanup-failure" $log
        Write-Host "postinstall-cleanup-failure kept $backup and exited 5."
    }
    finally {
        if ($locker -and -not $locker.HasExited) {
            Stop-Process -Id $locker.Id -Force -ErrorAction SilentlyContinue
        }
    }
    $exe = Join-Path $install "Shellmason.exe"
    Start-Process -FilePath $exe -ArgumentList @("--no-update-check") -WorkingDirectory $install | Out-Null
    $window = Wait-MainWindow "Shellmason" $exe
    Stop-Process -Id $window.Id -Force
    Write-Host "postinstall-cleanup-failure left a recoverable install."
    if (Test-Path -LiteralPath $backup) {
        Remove-Item -LiteralPath $backup -Recurse -Force
    }
    Uninstall-TestApp
}

function Invoke-StaleBackupRecovery {
    Install-Baseline
    $planted = Add-JunctionAndUserFile "stale-backup"
    $backup = Join-Path $env:ProgramFiles "Shellmason.upgrade-backup"
    if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
    $files = Join-Path $backup "files"
    New-Item -ItemType Directory -Force -Path $files | Out-Null
    $nativeErrors = $PSNativeCommandUseErrorActionPreference
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        & robocopy.exe $install $files /E /COPY:DAT /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
        $copyCode = $LASTEXITCODE
    }
    finally {
        $PSNativeCommandUseErrorActionPreference = $nativeErrors
    }
    if ($copyCode -ge 8) { throw "stale-backup could not copy the baseline into the leftover backup. robocopy exited $copyCode." }
    Set-Content -LiteralPath (Join-Path $backup "BACKUP.COMPLETE") -Value $baselineVersion -Encoding ascii
    $guard = Join-Path $PSScriptRoot "Protect-UpgradeBackup.ps1"
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $guard -Mode Lock -Path $backup
    if ($LASTEXITCODE -ne 0) { throw "stale-backup could not lock the leftover backup." }
    $corrupt = Join-Path $install (Get-ManifestRelativePath)
    Add-Content -LiteralPath $corrupt -Value "corrupt" -Encoding ascii
    $log = Join-Path $work "stale-backup.log"
    $upgrade = Start-Process -FilePath $setup -ArgumentList (@(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=$install", "/LOG=$log"
    )) -PassThru
    Wait-Setup $upgrade "stale-backup"
    Write-Host "stale-backup exit code $($upgrade.ExitCode)"
    if ($upgrade.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ } }
        throw "stale-backup expected exit 0, got $($upgrade.ExitCode)."
    }
    $logText = Get-Content -LiteralPath $log -Raw
    if ($logText -notmatch "Restoring that backup before this run continues") {
        throw "stale-backup log did not record the leftover restore."
    }
    if ($logText -notmatch "Removed files from the failed install") {
        throw "stale-backup log did not record the cleanup."
    }
    Assert-JunctionAndUserFile $planted "stale-backup"
    Assert-BackupGone "stale-backup"
    Write-Host "stale-backup restored the leftover backup, ran cleanup, and kept the user file and sentinel."
}

function Invoke-FailedUpgrade([string] $Label, [string[]] $SetupArgs, [string] $ExpectExe) {
    Install-Baseline
    $planted = Add-JunctionAndUserFile $Label
    $exe = Join-Path $install "Shellmason.exe"
    $before = @{}
    Get-InstallFiles | ForEach-Object {
        $before[(RelativePath $install $_)] = (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash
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
        Assert-JunctionAndUserFile $planted $Label
        Assert-BackupGone $Label
        $null = Assert-SetupLog $Label $log
        $window = Wait-MainWindow ([IO.Path]::GetFileNameWithoutExtension($ExpectExe)) (Join-Path $install $ExpectExe)
        if ($window.MainWindowTitle -ne "Shellmason") {
            throw "$Label window title was '$($window.MainWindowTitle)'."
        }
        Stop-Process -Id $window.Id -Force
        Write-Host "$Label restored $baselineVersion and reopened $($window.MainWindowTitle)."
    }
    finally {
        if ($locker -and -not $locker.HasExited) {
            Stop-Process -Id $locker.Id -Force -ErrorAction SilentlyContinue
        }
    }
}

function Copy-SetupToUpdateFolder([string] $SourceSetup) {
    $folder = Join-Path $env:TEMP ("Shellmason-update-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $folder | Out-Null
    $dest = Join-Path $folder (Split-Path -Leaf $SourceSetup)
    Copy-Item -LiteralPath $SourceSetup -Destination $dest
    return $dest
}

# The real updater starts the program, then quits it before setup lists processes.
function Stop-AppBeforeSetup {
    $exe = Join-Path $install "Shellmason.exe"
    Start-Process -FilePath $exe -ArgumentList @("--no-update-check") -WorkingDirectory $install | Out-Null
    $opened = Wait-MainWindow "Shellmason" $exe
    Write-Host "Stopping Shellmason pid $($opened.Id) before setup starts."
    Stop-Process -Id $opened.Id -Force
    $deadline = (Get-Date).AddSeconds(15)
    do {
        $left = @(Get-Process -Name "Shellmason" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
        if ($left.Count -eq 0) { return }
        Start-Sleep -Milliseconds 200
    } while ((Get-Date) -lt $deadline)
    throw "Shellmason.exe was still running when setup was about to start."
}

function Invoke-OneBadUpgrade([string] $Label, [string] $BadSetup, [string[]] $InstallArgs, [bool] $RequireDesktop) {
    $staleBackup = Join-Path $env:ProgramFiles "Shellmason.upgrade-backup"
    if (Test-Path -LiteralPath $staleBackup) {
        Remove-Item -LiteralPath $staleBackup -Recurse -Force
    }
    Install-Baseline -ExtraArgs $InstallArgs
    $planted = Add-JunctionAndUserFile $Label
    Stop-AppBeforeSetup
    $exe = Join-Path $install "Shellmason.exe"
    $before = @{}
    Get-InstallFiles | ForEach-Object {
        $before[(RelativePath $install $_)] = (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash
    }
    $tempRoot = [System.IO.Path]::GetTempPath()
    $tempBefore = @(Get-ChildItem -LiteralPath $tempRoot -Directory -Filter "is-*.tmp" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    $log = Join-Path $work "$Label.log"
    $copied = Copy-SetupToUpdateFolder $BadSetup
    Write-Host "$Label running $copied"
    $started = Get-Date
    $upgrade = Start-Process -FilePath $copied -ArgumentList ($oldUpdaterArgs + @("/DIR=$install", "/LOG=$log")) -PassThru
    Wait-Setup $upgrade $Label
    $elapsed = ((Get-Date) - $started).TotalSeconds
    Write-Host "$Label exit code $($upgrade.ExitCode) in $([int]$elapsed) s"
    if ($upgrade.ExitCode -ne 5) {
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ } }
        throw "$Label expected exit 5, got $($upgrade.ExitCode)."
    }
    $logText = Get-Content -LiteralPath $log -Raw
    if ($logText -notmatch "The installed files are left as that previous version") {
        throw "$Label log did not record the restored-version notice."
    }
    if ($logText -notmatch "Silent setup did not show a notice window") {
        throw "$Label silent setup did not record that it skipped the notice window."
    }
    $stableText = Assert-SetupLog $Label $log
    if ($stableText -notmatch "The setup log is ") {
        throw "$Label setup log did not name its own path."
    }
    Assert-BackupGone $Label
    Assert-Restored $before
    Assert-JunctionAndUserFile $planted $Label
    $unins = Join-Path $install "unins000.exe"
    foreach ($name in @("unins000.dat", "unins000.exe")) {
        if (-not $before.ContainsKey($name)) {
            throw "$baselineVersion did not have $name to compare."
        }
        $hash = (Get-FileHash -LiteralPath (Join-Path $install $name) -Algorithm SHA256).Hash
        if ($hash -ne $before[$name]) {
            throw "$Label $name hash does not match the $baselineVersion copy."
        }
    }
    Write-Host "$Label unins000.dat and unins000.exe hashes match the $baselineVersion copies."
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
        if (-not (Test-Path -LiteralPath $publicDesktop)) { throw "$Label did not find the desktop shortcut at $publicDesktop." }
        $publicTarget = $shell.CreateShortcut($publicDesktop).TargetPath
        if ($publicTarget -ne $exe) { throw "$Label desktop shortcut target '$publicTarget' is not $exe." }
        Write-Host "$Label required desktop shortcut $publicDesktop -> $publicTarget"
    }
    elseif ($desktopHits.Count -eq 0) {
        Write-Host "$Label no desktop shortcut was created, and none is left pointing at the install folder."
    }
    $display = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{E4B7C2A1-9F30-4D6E-8A12-5C7B9E0D3F48}_is1").DisplayVersion
    if ($display -ne $baselineVersion) { throw "$Label DisplayVersion was '$display'." }
    $tempAfter = @(Get-ChildItem -LiteralPath $tempRoot -Directory -Filter "is-*.tmp" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    $left = @($tempAfter | Where-Object { $tempBefore -notcontains $_ })
    if ($left.Count -gt 0) { throw "$Label leftover setup temp folder: $($left -join ', ')" }
    $window = Wait-MainWindow "Shellmason" $exe
    if ($window.MainWindowTitle -ne "Shellmason") { throw "$Label title was '$($window.MainWindowTitle)'." }
    Stop-Process -Id $window.Id -Force
    Write-Host "$Label restored $baselineVersion, removed the backup, and relaunched Shellmason."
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
    Write-Host "$Label uninstaller removed the restored $baselineVersion files, its unins000 files, and the ARP key."
}

function Invoke-MismatchCleanupFailure([string] $BadSetup) {
    Install-Baseline
    $rel = Get-ManifestRelativePath
    $target = Join-Path $install $rel
    if (-not (Test-Path -LiteralPath $target)) { throw "mismatch-cleanup-failure baseline is missing $rel." }
    $backup = Join-Path $env:ProgramFiles "Shellmason.upgrade-backup"
    $backupFile = Join-Path $backup "files\$rel"
    $marker = Join-Path $backup "BACKUP.COMPLETE"
    $log = Join-Path $work "mismatch-cleanup-failure.log"
    $upgrade = Start-Process -FilePath $BadSetup -ArgumentList (@(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=$install", "/LOG=$log"
    )) -PassThru
    $deadline = (Get-Date).AddSeconds(120)
    while (-not (Test-Path -LiteralPath $marker)) {
        if ($upgrade.HasExited) { throw "mismatch-cleanup-failure setup exited before the backup was marked complete." }
        if ((Get-Date) -gt $deadline) { throw "mismatch-cleanup-failure backup was not marked complete." }
        Start-Sleep -Milliseconds 50
    }
    if (-not (Test-Path -LiteralPath $backupFile)) { throw "mismatch-cleanup-failure backup is missing $rel." }
    Remove-Item -LiteralPath $backupFile -Force
    $locker = $null
    try {
        $sawMismatch = $false
        $lockBy = (Get-Date).AddSeconds(180)
        while (-not $upgrade.HasExited -and (Get-Date) -lt $lockBy) {
            if ((Test-Path -LiteralPath $log) -and ((Get-Content -LiteralPath $log -Raw -ErrorAction SilentlyContinue) -match "did not match the manifest")) {
                $sawMismatch = $true
                $locker = Start-FileLock $target
                break
            }
            Start-Sleep -Milliseconds 50
        }
        if (-not $sawMismatch -and -not $upgrade.HasExited) {
            throw "mismatch-cleanup-failure log did not record the manifest mismatch before setup exited."
        }
        Wait-Setup $upgrade "mismatch-cleanup-failure"
        Write-Host "mismatch-cleanup-failure exit code $($upgrade.ExitCode)"
        if (-not (Test-Path -LiteralPath $log)) { throw "mismatch-cleanup-failure did not write $log." }
        $logText = Get-Content -LiteralPath $log -Raw
        if ($logText -notmatch "did not match the manifest") {
            Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ }
            throw "mismatch-cleanup-failure log did not record the manifest mismatch."
        }
        if ($logText -notmatch "restored-file cleanup failed") {
            Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ }
            throw "mismatch-cleanup-failure log did not record the cleanup failure."
        }
        if ($upgrade.ExitCode -ne 5) {
            Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ }
            throw "mismatch-cleanup-failure expected exit 5, got $($upgrade.ExitCode)."
        }
        if (-not (Test-Path -LiteralPath $marker)) {
            throw "mismatch-cleanup-failure deleted the upgrade backup."
        }
        Write-Host "mismatch-cleanup-failure kept $backup and exited 5."
    }
    finally {
        if ($locker -and -not $locker.HasExited) {
            Stop-Process -Id $locker.Id -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path -LiteralPath $backup) {
            Remove-Item -LiteralPath $backup -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    Uninstall-TestApp
}

function Invoke-BadManifest {
    $manifest = Join-Path $PSScriptRoot "InstallManifest.txt"
    $publishManifest = Join-Path $root "artifacts\publish\InstallManifest.txt"
    if (-not (Test-Path -LiteralPath $manifest)) { throw "InstallManifest.txt was not written." }
    $savedManifest = [System.IO.File]::ReadAllBytes($manifest)
    $setupHash = (Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash
    $iscc = Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"
    if (-not (Test-Path -LiteralPath $iscc)) {
        $iscc = Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe"
    }
    if (-not (Test-Path -LiteralPath $iscc)) { throw "ISCC.exe was not found." }
    $badDir = Join-Path $root "artifacts\bad-manifest"
    New-Item -ItemType Directory -Force -Path $badDir | Out-Null
    $badLeaf = "Shellmason-Setup-$version-BADMANIFEST-TEST"
    $badExe = Join-Path $badDir "$badLeaf.exe"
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
        $badDirIss = ((Resolve-Path $badDir).Path).Replace('\', '/')
        # /O and /F keep this build out of artifacts\Shellmason-Setup-<version>.exe.
        & $iscc "/DAppVersion=$version" "/DPublishDir=$publishIss" "/DRepoRoot=$rootIss" "/O$badDirIss" "/F$badLeaf" (Join-Path $PSScriptRoot "Shellmason.iss")
        if ($LASTEXITCODE -ne 0) { throw "Could not rebuild setup with a bad manifest." }
        if (-not (Test-Path -LiteralPath $badExe)) { throw "Bad-manifest setup was not written to $badExe." }
        $afterHash = (Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash
        if ($afterHash -ne $setupHash) { throw "The bad-manifest build changed the real setup." }
        $badHash = (Get-FileHash -LiteralPath $badExe -Algorithm SHA256).Hash.ToLowerInvariant()
        $utf8Sum = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::WriteAllText("$badExe.sha256", "$badHash  $(Split-Path -Leaf $badExe)$([Environment]::NewLine)", $utf8Sum)
        Write-Host "Saved bad-manifest test installer $badHash"

        Invoke-OneBadUpgrade "bad-manifest" $badExe @() $false
        Invoke-OneBadUpgrade "bad-manifest-desktop" $badExe @("/TASKS=desktopicon") $true
        Invoke-MismatchCleanupFailure $badExe
    }
    finally {
        [System.IO.File]::WriteAllBytes($manifest, $savedManifest)
        if (Test-Path -LiteralPath $publishManifest) {
            Copy-Item -LiteralPath $manifest -Destination $publishManifest -Force
        }
    }
}

$oldUpdaterArgs = @("/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/CLOSEAPPLICATIONS")

try {
    if ($Case -ne "Mismatch") {
    Invoke-CleanupJunctionCase
    Invoke-CleanupFailure
    Invoke-PostInstallCleanupFailure
    Invoke-StaleBackupRecovery
    Invoke-FailedUpgrade "relaunch-flag" @(
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/CLOSEAPPLICATIONS", "/RELAUNCH"
    ) "Shellmason.exe"

    $exe = Join-Path $install "Shellmason.exe"
    $shortcut = Join-Path $work "Shellmason.lnk"
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($shortcut)
    $link.TargetPath = $exe
    $link.WorkingDirectory = $install
    $link.Save()
    Start-Process -FilePath $shortcut -ArgumentList "--no-update-check" | Out-Null
    $fromShortcut = Wait-MainWindow "Shellmason" $exe
    if ($fromShortcut.MainWindowTitle -ne "Shellmason") {
        throw "Shortcut title was '$($fromShortcut.MainWindowTitle)'."
    }
    Stop-Process -Id $fromShortcut.Id -Force
    Write-Host "Shortcut started Shellmason."

    # Abort with the older updater argument list, from the updater's download folder, app already gone.
    Install-Baseline
    Stop-AppBeforeSetup
    $before = @{}
    Get-InstallFiles | ForEach-Object {
        $before[(RelativePath $install $_)] = (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash
    }
    $late = Select-FileToLock
    $locker = Start-FileLock $late.FullName
    Start-Sleep -Seconds 2
    $log = Join-Path $work "old-updater-abort.log"
    $copied = Copy-SetupToUpdateFolder $setup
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
        Assert-BackupGone "old-updater-abort"
        try {
            $window = Wait-MainWindow "Shellmason" $exe
        }
        catch {
            if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Select-Object -Last 80 | ForEach-Object { Write-Host $_ } }
            throw
        }
        if ($window.MainWindowTitle -ne "Shellmason") { throw "old-updater-abort title was '$($window.MainWindowTitle)'." }
        Stop-Process -Id $window.Id -Force
        Write-Host "Old updater abort reopened Shellmason without /RELAUNCH."
    }
    finally {
        if ($locker -and -not $locker.HasExited) {
            Stop-Process -Id $locker.Id -Force -ErrorAction SilentlyContinue
        }
    }

    # Successful silent install from that same download folder, app already gone.
    Install-Baseline
    $upgradePlanted = Add-JunctionAndUserFile "old-updater-success"
    $staleRuntime = Join-Path $install "mscordaccore_stale_upgrade_test.dll"
    Set-Content -LiteralPath $staleRuntime -Value "stale" -Encoding ascii
    $staleHost = Join-Path $install "elevated-host\mscordaccore_stale_host_test.dll"
    if (Test-Path -LiteralPath (Join-Path $install "elevated-host")) {
        Set-Content -LiteralPath $staleHost -Value "stale" -Encoding ascii
    }
    Stop-AppBeforeSetup
    $log = Join-Path $work "old-updater-success.log"
    $copied = Copy-SetupToUpdateFolder $setup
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
    if (Test-Path -LiteralPath $staleRuntime) { throw "Successful upgrade left $staleRuntime." }
    if (Test-Path -LiteralPath $staleHost) { throw "Successful upgrade left $staleHost." }
    if (-not (Test-Path -LiteralPath $upgradePlanted.Sentinel)) {
        throw "Successful upgrade deleted the sentinel outside the install folder."
    }
    Write-Host "old-updater-success kept the junction sentinel."
    Assert-BackupGone "old-updater-success"
    $window = Wait-MainWindow "Shellmason" $newExe
    if ($window.MainWindowTitle -ne "Shellmason") { throw "old-updater-success title was '$($window.MainWindowTitle)'." }
    $extra = @(Get-Process -Name "Shellmason" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $newExe -and $_.Id -ne $window.Id })
    if ($extra.Count -gt 0) { throw "Successful silent upgrade opened more than one Shellmason.exe." }
    Stop-Process -Id $window.Id -Force
    Write-Host "Old updater success opened one Shellmason window without /RELAUNCH."

    # Locked runtime DLLs. Record whether Restart Manager killed the locker.
    # The tree must be a full new install or a full baseline restore, never a mix.
    Install-Baseline
    $exe = Join-Path $install "Shellmason.exe"
    $before = @{}
    Get-InstallFiles | ForEach-Object {
        $before[(RelativePath $install $_)] = (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash
    }
    $runtimeNames = @("coreclr.dll", "hostfxr.dll", "System.Private.CoreLib.dll")
    $lockers = @()
    foreach ($name in $runtimeNames) {
        $found = Get-ChildItem -LiteralPath $install -Recurse -File -Filter $name | Select-Object -First 1
        if ($null -eq $found) { throw "$baselineVersion is missing $name." }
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
        $oldOk = $true
        foreach ($rel in $before.Keys) {
            $path = Join-Path $install $rel
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $oldOk = $false; break }
            $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
            if ($hash -ne $before[$rel]) { $oldOk = $false; break }
        }
        # The baseline and this build can be the same 0.5.3 files, so the exit code decides.
        if (($upgrade.ExitCode -eq 0) -and $newOk) {
            Write-Host "runtime-dll-lock end state: full new install matching the manifest"
        }
        elseif (($upgrade.ExitCode -eq 5) -and $oldOk) {
            Write-Host "runtime-dll-lock end state: full restore of $baselineVersion"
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
    Assert-NoHandoffFiles "end-of-run"
}
finally {
    Stop-App
    Uninstall-TestApp
}
