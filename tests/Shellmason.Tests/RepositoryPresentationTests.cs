// Personal project by Thomas Schueler.
// Developed on personal time using personal equipment.
// Not related to any employment.

using Shellmason.Tests.Support;

namespace Shellmason.Tests;

public class RepositoryPresentationTests
{
    private static string Root => Path.GetDirectoryName(Repo.CommandTreePath())!;

    private static string Read(string relative) =>
        File.ReadAllText(Path.Combine(Root, relative.Replace('/', Path.DirectorySeparatorChar)));

    [Fact]
    public void Readme_leads_with_the_product_and_keeps_the_ownership_statement()
    {
        var readme = Read("README.md");
        const string ownership =
            "This project is a personal side project created by Thomas Schueler (T2112 / thomas@schuelertech.com) entirely on personal time using personal equipment and resources. It is not related to any employment, has no connection to any employer, and no employer resources, time, code, or intellectual property were used in its creation or development.";

        var value = readme.IndexOf("Shellmason builds a PowerShell command from cascading menus", StringComparison.Ordinal);
        var names = readme.IndexOf("## Names", StringComparison.Ordinal);
        var what = readme.IndexOf("## What it is", StringComparison.Ordinal);
        var shots = readme.IndexOf("## Screenshots", StringComparison.Ordinal);
        var install = readme.IndexOf("## Install", StringComparison.Ordinal);
        var usage = readme.IndexOf("## Usage", StringComparison.Ordinal);
        var stack = readme.IndexOf("## Tech stack", StringComparison.Ordinal);
        var architecture = readme.IndexOf("## Architecture", StringComparison.Ordinal);
        var links = readme.IndexOf("## Changelog and issues", StringComparison.Ordinal);
        var owned = readme.IndexOf(ownership, StringComparison.Ordinal);

        Assert.True(value >= 0 && names > value && names < what);
        Assert.True(what < shots && shots < install && install < usage);
        Assert.True(usage < stack && stack < architecture && architecture < links && links < owned);
        Assert.Contains("Personal project by Thomas Schueler, built on personal time and equipment. See [OWNERSHIP.md](OWNERSHIP.md).", readme, StringComparison.Ordinal);
        Assert.Contains("**Personal Project — Developed on Personal Time and Equipment**", readme, StringComparison.Ordinal);
        Assert.Contains("All rights reserved to the author unless otherwise licensed.", readme, StringComparison.Ordinal);
        const string naming = "The repository is [T2112/Shellmason](https://github.com/T2112/Shellmason). The program file is `Shellmason.exe`.";
        Assert.Contains(naming, readme, StringComparison.Ordinal);
        Assert.Equal(1, Count(readme, naming));
        const string formerName =
            "This repository was formerly T2112/ps-gui-builder (old URLs redirect). The sister project Rummagarr lives at [https://github.com/T2112/Rummagarr](https://github.com/T2112/Rummagarr) (formerly lidarr-soulseek).";
        Assert.Contains(formerName, readme, StringComparison.Ordinal);
        Assert.Equal(1, Count(readme, "ps-gui-builder"));
        Assert.DoesNotContain("github.com/T2112/ps-gui-builder", readme, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("docs/screenshots/README.md", readme, StringComparison.Ordinal);
        Assert.Contains("https://github.com/T2112/Shellmason/releases/latest", readme, StringComparison.Ordinal);
        Assert.Contains("https://api.github.com/repos/T2112/Shellmason/releases/latest", readme, StringComparison.Ordinal);
        Assert.Contains("SmartScreen", readme, StringComparison.Ordinal);
        Assert.Contains("scripts/New-ReleaseNotes.ps1", readme, StringComparison.Ordinal);
        Assert.Contains("[CHANGELOG.md](CHANGELOG.md)", readme, StringComparison.Ordinal);
        Assert.Contains("https://github.com/T2112/Shellmason/issues", readme, StringComparison.Ordinal);
        Assert.Contains("Point `SHELLMASON_SHELL` at a PowerShell 7 executable", readme, StringComparison.Ordinal);
        Assert.Contains("--no-update-check", readme, StringComparison.Ordinal);
        Assert.Contains("%ProgramData%\\Shellmason\\logs\\setup-<timestamp>-<id>.log", readme, StringComparison.Ordinal);
        Assert.DoesNotContain("%TEMP%\\Shellmason-logs\\setup-<timestamp>-<id>.log", readme, StringComparison.Ordinal);
        Assert.DoesNotContain("Setup always writes", readme, StringComparison.Ordinal);
        Assert.Contains("When `SHELLMASON_SHELL` is not set, `PSGUIBUILDER_SHELL` is still read.", readme, StringComparison.Ordinal);
    }

    [Fact]
    public void License_is_standard_mit_and_the_addendum_stays_in_ownership()
    {
        var license = Read("LICENSE").Replace("\r\n", "\n", StringComparison.Ordinal);
        var ownership = Read("OWNERSHIP.md");

        Assert.StartsWith("MIT License\n\nCopyright (c) 2026 Thomas Schueler\n", license, StringComparison.Ordinal);
        Assert.Contains("THE SOFTWARE IS PROVIDED \"AS IS\"", license, StringComparison.Ordinal);
        Assert.EndsWith("SOFTWARE.\n", license, StringComparison.Ordinal);
        Assert.DoesNotContain("No employer resources", license, StringComparison.Ordinal);
        Assert.DoesNotContain("---", license, StringComparison.Ordinal);
        Assert.Contains("Personal project developed by Thomas Schueler on personal time using personal equipment.", ownership, StringComparison.Ordinal);
        Assert.Contains("Not related to employment. No employer resources were used. This is a personal side project.", ownership, StringComparison.Ordinal);
        Assert.Contains("Version 0.2.0 was built the same way: personal time, personal equipment, no employer resources.", ownership, StringComparison.Ordinal);
        Assert.Contains("Version 0.3.0 was built the same way: personal time, personal equipment, no employer resources.", ownership, StringComparison.Ordinal);
        Assert.Contains("No employer resources were used.", Read("ARCHITECTURE.md"), StringComparison.Ordinal);
    }

    [Fact]
    public void Issue_templates_security_note_and_screenshot_list_exist()
    {
        var shots = Read("docs/screenshots/README.md");
        Assert.Contains("cascading-menus.png", shots, StringComparison.Ordinal);
        Assert.Contains("sentence-form.png", shots, StringComparison.Ordinal);
        Assert.Contains("output-pane.png", shots, StringComparison.Ordinal);
        Assert.Contains("I Want To:", shots, StringComparison.Ordinal);
        Assert.Contains("not in the repository yet", shots, StringComparison.Ordinal);
        Assert.DoesNotContain(".png)", Read("README.md"), StringComparison.Ordinal);

        Assert.Contains("thomas@schuelertech.com", Read("SECURITY.md"), StringComparison.Ordinal);
        Assert.Contains("name: Bug report", Read(".github/ISSUE_TEMPLATE/bug_report.yml"), StringComparison.Ordinal);
        Assert.Contains("name: Feature request", Read(".github/ISSUE_TEMPLATE/feature_request.yml"), StringComparison.Ordinal);
        Assert.Contains("cascading menus and a fill-in sentence", Read("docs/showcase.md"), StringComparison.Ordinal);
        Assert.Contains("powershell", Read("docs/showcase.md"), StringComparison.Ordinal);
        Assert.Contains("command-builder", Read("docs/showcase.md"), StringComparison.Ordinal);
        Assert.Contains("InfoBeforeFile={#RepoRoot}\\OWNERSHIP.md", Read("installer/Shellmason.iss"), StringComparison.Ordinal);
        Assert.Contains("https://github.com/T2112/Shellmason", Read("docs/showcase.md"), StringComparison.Ordinal);
        Assert.DoesNotContain("ps-gui-builder", Read("docs/showcase.md"), StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void Repository_urls_and_the_program_file_use_shellmason()
    {
        var files = new[]
        {
            "README.md",
            "ARCHITECTURE.md",
            "CHANGELOG.md",
            "SECURITY.md",
            "docs/showcase.md",
            "docs/screenshots/README.md",
            ".github/ISSUE_TEMPLATE/config.yml",
            ".github/ISSUE_TEMPLATE/bug_report.yml",
            ".github/ISSUE_TEMPLATE/feature_request.yml",
            ".github/workflows/ci.yml",
            ".github/workflows/cleanup-artifacts.yml",
            "Directory.Build.props",
            "src/Shellmason.Core/Updates/UpdateRelease.cs",
            "src/Shellmason/Shellmason.csproj",
            "installer/Shellmason.iss",
            "installer/build.ps1"
        };
        foreach (var relative in files)
        {
            var text = Read(relative);
            if (relative == "README.md")
            {
                const string former = "This repository was formerly T2112/ps-gui-builder (old URLs redirect).";
                Assert.Equal(1, Count(text, former));
                text = text.Replace(former, "", StringComparison.Ordinal);
            }

            Assert.DoesNotContain("ps-gui-builder", text, StringComparison.OrdinalIgnoreCase);
        }

        var props = Read("Directory.Build.props");
        Assert.Contains("<RepositoryUrl>https://github.com/T2112/Shellmason</RepositoryUrl>", props, StringComparison.Ordinal);
        Assert.Contains("<PackageProjectUrl>https://github.com/T2112/Shellmason</PackageProjectUrl>", props, StringComparison.Ordinal);
        Assert.Contains("<AssemblyName>Shellmason</AssemblyName>", Read("src/Shellmason/Shellmason.csproj"), StringComparison.Ordinal);

        var setup = Read("installer/Shellmason.iss");
        Assert.Contains("OutputBaseFilename=Shellmason-Setup-{#AppVersion}", setup, StringComparison.Ordinal);
        Assert.Contains("{app}\\Shellmason.exe", setup, StringComparison.Ordinal);
        Assert.Contains("{app}\\PsGuiBuilder.exe", setup, StringComparison.Ordinal);
        Assert.Contains("AppId={{E4B7C2A1-9F30-4D6E-8A12-5C7B9E0D3F48}", setup, StringComparison.Ordinal);
        Assert.Contains("UsePreviousAppDir=yes", setup, StringComparison.Ordinal);
        Assert.Contains("DisableDirPage=auto", setup, StringComparison.Ordinal);

        Assert.Equal("https://api.github.com/repos/T2112/Shellmason/releases/latest", Shellmason.Core.Updates.UpdateRelease.LatestReleaseUrl);
        Assert.Equal("https://github.com/T2112/Shellmason/releases/latest", Shellmason.Core.Updates.UpdateRelease.ReleasesPageUrl);
        Assert.Equal("Shellmason-Setup-0.4.0.exe", Shellmason.Core.Updates.UpdateRelease.InstallerName("0.4.0"));
    }

    [Fact]
    public void Upgrade_removes_old_psguibuilder_binaries_and_launches_the_new_elevated_host()
    {
        var setup = Read("installer/Shellmason.iss");
        var runner = Read("src/Shellmason/Execution/ElevatedCommandRunner.cs");
        var host = Read("src/Shellmason.ElevatedHost/Program.cs");
        var build = Read("installer/build.ps1");

        var removed = new[]
        {
            "PsGuiBuilder.exe",
            "PsGuiBuilder.dll",
            "PsGuiBuilder.deps.json",
            "PsGuiBuilder.runtimeconfig.json",
            "PsGuiBuilder.Core.dll",
            "PsGuiBuilder.PowerShell.dll",
            "PsGuiBuilder.ElevatedHost.exe",
            "PsGuiBuilder.ElevatedHost.dll",
            "PsGuiBuilder.ElevatedHost.deps.json",
            "PsGuiBuilder.ElevatedHost.runtimeconfig.json",
            @"elevated-host\PsGuiBuilder.ElevatedHost.exe",
            @"elevated-host\PsGuiBuilder.ElevatedHost.dll",
            @"elevated-host\PsGuiBuilder.ElevatedHost.deps.json",
            @"elevated-host\PsGuiBuilder.ElevatedHost.runtimeconfig.json",
            @"elevated-host\PsGuiBuilder.Core.dll",
        };

        var installDelete = setup[setup.IndexOf("[InstallDelete]", StringComparison.Ordinal)..setup.IndexOf("[Run]", StringComparison.Ordinal)];
        Assert.DoesNotContain("{app}\\PsGuiBuilder.exe", installDelete, StringComparison.Ordinal);
        foreach (var name in removed)
            Assert.Contains("DeleteFile(ExpandConstant('{app}\\" + name + "'));", setup, StringComparison.Ordinal);

        Assert.DoesNotContain("{app}\\PsGuiBuilder.installed", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("Type: files; Name: \"{app}\\elevated-host\\Shellmason.ElevatedHost.exe\"", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("Type: files; Name: \"{app}\\Shellmason.ElevatedHost.exe\"", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("AppMutex=", setup, StringComparison.Ordinal);
        Assert.Contains("do not create a named mutex", setup, StringComparison.Ordinal);
        Assert.Contains("function PrepareToInstall(var NeedsRestart: Boolean): String;", setup, StringComparison.Ordinal);
        Assert.Contains("ExtractTemporaryFile('Close-InstalledShellmason.ps1')", setup, StringComparison.Ordinal);
        Assert.Contains("WizardSilent", setup, StringComparison.Ordinal);
        Assert.Contains("Setup did not change the installed files.", setup, StringComparison.Ordinal);
        Assert.Contains("DeleteFile(ListPath)", setup, StringComparison.Ordinal);
        Assert.Contains("Shellmason (or its older PsGuiBuilder version or its admin helper) is running", setup, StringComparison.Ordinal);
        Assert.Contains("procedure DeinitializeSetup", setup, StringComparison.Ordinal);
        Assert.Contains("ExecAsOriginalUser(Exe, Params, '', SW_SHOWNORMAL, ewNoWait, Code)", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("Exec(Exe, Params,", setup, StringComparison.Ordinal);
        Assert.Contains("if WizardSilent then", setup, StringComparison.Ordinal);
        Assert.Contains("if not RelaunchRequested then", setup, StringComparison.Ordinal);
        Assert.Contains("if CheckRunningApps = RunCheckRunning then", setup, StringComparison.Ordinal);
        Assert.Contains("if CheckRunningApps <> RunCheckNotRunning then", setup, StringComparison.Ordinal);
        Assert.Contains("else if not ClosedRunningApps then", setup, StringComparison.Ordinal);
        Assert.Contains("function CheckRunningApps: Integer;", setup, StringComparison.Ordinal);
        Assert.Contains("Log('Could not check whether the program is still running.", setup, StringComparison.Ordinal);
        Assert.Contains("CmdHas('/RELAUNCH')", setup, StringComparison.Ordinal);
        Assert.Contains("CmdHas('/CLOSEAPPLICATIONS') and SetupCameFromUpdateDownload", setup, StringComparison.Ordinal);
        Assert.Contains("function SetupCameFromUpdateDownload: Boolean;", setup, StringComparison.Ordinal);
        Assert.Contains("Shellmason-update-", setup, StringComparison.Ordinal);
        Assert.Contains("SameDir(Parent, OriginalUserTemp)", setup, StringComparison.Ordinal);
        Assert.Contains("Resolve-OriginalUserTemp.ps1", setup, StringComparison.Ordinal);
        Assert.Contains("Setup cannot use the log folder ", setup, StringComparison.Ordinal);
        var tempScript = Read("installer/Resolve-OriginalUserTemp.ps1");
        Assert.Contains("DoNotExpandEnvironmentNames", tempScript, StringComparison.Ordinal);
        Assert.Contains("ProfileImagePath", tempScript, StringComparison.Ordinal);
        Assert.DoesNotContain("ExpandEnvironmentVariables", tempScript, StringComparison.Ordinal);
        Assert.Contains("Protect-SetupLog.ps1", setup, StringComparison.Ordinal);
        Assert.Contains("{commonappdata}\\Shellmason\\logs", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("OriginalUserHandoffFile", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("GetEnv('PUBLIC')", setup, StringComparison.Ordinal);
        Assert.Contains("ewNoWait, Code", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("ExtractFileName(Parent), 'Temp'", setup, StringComparison.Ordinal);
        Assert.Contains("procedure ShowNotice(const Message: String);", setup, StringComparison.Ordinal);
        Assert.Contains("Silent setup did not show a notice window.", setup, StringComparison.Ordinal);
        Assert.Contains("The setup log is ", setup, StringComparison.Ordinal);
        Assert.Contains("Shellmason\\logs", setup, StringComparison.Ordinal);
        Assert.Contains("--no-update-check", setup, StringComparison.Ordinal);
        Assert.Contains("Remove-FilesNotInBackup.ps1", setup, StringComparison.Ordinal);
        Assert.Contains("The backup was left at ", setup, StringComparison.Ordinal);
        Assert.Contains("-ManifestPath ", setup, StringComparison.Ordinal);
        var cleanup = Read("installer/Remove-FilesNotInBackup.ps1");
        Assert.Contains("EnumerateFileSystemEntries", cleanup, StringComparison.Ordinal);
        Assert.Contains("ReparsePoint", cleanup, StringComparison.Ordinal);
        Assert.DoesNotContain("Get-ChildItem", cleanup, StringComparison.Ordinal);
        Assert.Contains("Test-UnderRoot", cleanup, StringComparison.Ordinal);
        Assert.Contains("Test-DriveRoot", cleanup, StringComparison.Ordinal);
        Assert.Contains("Assert-AncestorsNotReparse", cleanup, StringComparison.Ordinal);
        Assert.Contains("Original user temp is ", setup, StringComparison.Ordinal);
        Assert.Contains("Setup could not remove every leftover file from the previous upgrade.", setup, StringComparison.Ordinal);
        Assert.Contains("FinishInterruptedInstall", setup, StringComparison.Ordinal);
        Assert.Contains("Retrying cleanup of the leftover upgrade backup.", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("ExecAsOriginalUser(PowershellExe,", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("System.Windows.Forms.MessageBox", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("function BackupIsOlderThanInstalled", setup, StringComparison.Ordinal);
        Assert.Contains("The previous version will be put back.", setup, StringComparison.Ordinal);
        Assert.Contains("[Run] postinstall is processed after ssPostInstall", setup, StringComparison.Ordinal);
        Assert.Contains("Could not remove the upgrade backup at ", setup, StringComparison.Ordinal);
        Assert.Contains("InstallManifest.txt", setup, StringComparison.Ordinal);
        Assert.Contains("function ShippedManifestMatches: Boolean;", setup, StringComparison.Ordinal);
        Assert.Contains("The installed files are left as that previous version.", setup, StringComparison.Ordinal);
        Assert.Contains("function GetCustomSetupExitCode: Integer;", setup, StringComparison.Ordinal);
        Assert.Contains("ExtractFileName(RemoveBackslash(ExpandConstant('{tmp}')))", setup, StringComparison.Ordinal);
        Assert.Contains("could not run the install check", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("HaltWithCode", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("CoCreateGuid", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("shellmason-restore-failed.ps1'", setup, StringComparison.Ordinal);
        Assert.Contains("if RestoreFailed then", setup, StringComparison.Ordinal);
        Assert.Contains("{autopf}\\Shellmason.upgrade-backup", setup, StringComparison.Ordinal);
        Assert.Contains("Ignoring an older upgrade backup in ProgramData. It is not restored.", setup, StringComparison.Ordinal);
        var guard = Read("installer/Protect-UpgradeBackup.ps1");
        Assert.Contains("S-1-5-32-544", guard, StringComparison.Ordinal);
        Assert.Contains("S-1-5-18", guard, StringComparison.Ordinal);
        Assert.Contains("S-1-5-32-545", guard, StringComparison.Ordinal);
        Assert.Contains("S-1-5-11", guard, StringComparison.Ordinal);
        Assert.Contains("\"S-1-1-0\"", guard, StringComparison.Ordinal);
        Assert.Contains("Assert-AdminOwner $parent", guard, StringComparison.Ordinal);
        Assert.Contains("The installed files match the manifest. Retrying cleanup of the leftover upgrade backup.", setup, StringComparison.Ordinal);
        Assert.Contains("Assert-ParentNotWritableByUsers", guard, StringComparison.Ordinal);
        Assert.Contains("S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464", guard, StringComparison.Ordinal);
        Assert.Contains("Protect-UpgradeBackup.ps1", setup, StringComparison.Ordinal);
        Assert.Contains("BackupCreated", setup, StringComparison.Ordinal);
        Assert.Contains("FolderBytes(Source) * 2", setup, StringComparison.Ordinal);
        Assert.Contains("LowerCase(RelativeName)", setup, StringComparison.Ordinal);
        Assert.Contains("RuntimeKeep.txt", setup, StringComparison.Ordinal);
        Assert.Contains("function KeepListHas", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("OldRuntimeSize", setup, StringComparison.Ordinal);
        Assert.Contains("function RecoverStaleBackup: Boolean;", setup, StringComparison.Ordinal);
        Assert.Contains("RobocopyCopy(BackupFiles, ExpandConstant('{app}'), '/E')", setup, StringComparison.Ordinal);
        Assert.Contains("function BackupRoot: String; forward;", setup, StringComparison.Ordinal);
        Assert.Contains("CleanupFailed then", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("if InstallCompleted or (not ClosedRunningApps) then", setup, StringComparison.Ordinal);
        var closeCall = setup.IndexOf("RunInstalledAppScript(AppDir, 'Close'", StringComparison.Ordinal);
        var closedFlag = setup.IndexOf("ClosedRunningApps := True", StringComparison.Ordinal);
        Assert.True(closeCall >= 0 && closedFlag > closeCall);
        Assert.Contains("'--update-aborted '", setup, StringComparison.Ordinal);
        Assert.Contains("'{app}\\PsGuiBuilder.exe'", setup, StringComparison.Ordinal);
        var closer = Read("installer/Close-InstalledShellmason.ps1");
        Assert.Contains("Join-Path $root \"PsGuiBuilder.exe\"", closer, StringComparison.Ordinal);
        Assert.Contains("Join-Path $root \"Shellmason.exe\"", closer, StringComparison.Ordinal);
        Assert.Contains("Join-Path $root \"elevated-host\\PsGuiBuilder.ElevatedHost.exe\"", closer, StringComparison.Ordinal);
        Assert.Contains("Join-Path $root \"elevated-host\\Shellmason.ElevatedHost.exe\"", closer, StringComparison.Ordinal);
        Assert.Contains("CloseMainWindow", closer, StringComparison.Ordinal);
        Assert.Contains("IsNullOrWhiteSpace($path)", closer, StringComparison.Ordinal);
        Assert.Contains("EndsWith(\"ElevatedHost.exe\"", closer, StringComparison.Ordinal);
        Assert.Contains("function Test-StillTarget", closer, StringComparison.Ordinal);
        Assert.Contains("if (-not (Test-StillTarget -ProcessId $live.Id -Targets $targets))", closer, StringComparison.Ordinal);
        Assert.Contains("Stop-Process -Id $live.Id -Force", closer, StringComparison.Ordinal);
        Assert.Contains("[ValidateSet(\"List\", \"Close\")]", closer, StringComparison.Ordinal);
        Assert.Contains("{autoprograms}\\PowerShell GUI Command Builder\\*.lnk", setup, StringComparison.Ordinal);
        Assert.Contains("{autodesktop}\\PowerShell GUI Command Builder.lnk", setup, StringComparison.Ordinal);
        Assert.Contains("{userappdata}\\PsGuiBuilder\\command-tree.json", setup, StringComparison.Ordinal);
        Assert.Contains("OutputBaseFilename=Shellmason-Setup-{#AppVersion}", setup, StringComparison.Ordinal);
        Assert.Contains("AppId={{E4B7C2A1-9F30-4D6E-8A12-5C7B9E0D3F48}", setup, StringComparison.Ordinal);
        Assert.Contains("UsePreviousAppDir=yes", setup, StringComparison.Ordinal);
        Assert.Contains("DisableDirPage=auto", setup, StringComparison.Ordinal);
        Assert.Contains("DefaultDirName={autopf}\\Shellmason", setup, StringComparison.Ordinal);
        Assert.Contains("CloseApplications=yes", setup, StringComparison.Ordinal);
        Assert.Contains("RestartApplications=no", setup, StringComparison.Ordinal);
        Assert.Contains("Filename: \"{app}\\Shellmason.exe\"", setup, StringComparison.Ordinal);
        var updater = Read("src/Shellmason.Core/Updates/UpdateTransfer.cs");
        Assert.Contains("\"/VERYSILENT\", \"/SUPPRESSMSGBOXES\", \"/NORESTART\", \"/SP-\", \"/CLOSEAPPLICATIONS\"", updater, StringComparison.Ordinal);
        Assert.Contains("return \"/LOG=\"", updater, StringComparison.Ordinal);
        Assert.Contains("AbortedArgument = \"--update-aborted\"", updater, StringComparison.Ordinal);
        Assert.Contains("args[^1] = \"/RELAUNCH\"", updater, StringComparison.Ordinal);
        Assert.DoesNotContain("/DIR=", updater, StringComparison.Ordinal);
        Assert.Contains("placeholder: \"0.5.3\"", Read(".github/ISSUE_TEMPLATE/bug_report.yml"), StringComparison.Ordinal);
        Assert.Contains("Filename: \"{app}\\Shellmason.exe\"; Description: \"Launch Shellmason\"", setup, StringComparison.Ordinal);
        Assert.Contains("skipifsilent runasoriginaluser", setup, StringComparison.Ordinal);
        Assert.Contains("function ShouldOfferLaunch: Boolean;", setup, StringComparison.Ordinal);
        Assert.Contains("procedure LaunchAfterSilentSuccess;", setup, StringComparison.Ordinal);
        Assert.Contains("mscordaccore_*.dll", setup, StringComparison.Ordinal);
        Assert.Contains("User Pinned\\TaskBar", setup, StringComparison.Ordinal);
        Assert.Contains("procedure CurUninstallStepChanged", setup, StringComparison.Ordinal);
        Assert.DoesNotContain("unins000.dat", setup, StringComparison.Ordinal);

        Assert.Contains("elevated-host\", \"Shellmason.ElevatedHost.exe\"", runner, StringComparison.Ordinal);
        Assert.Contains("\"Shellmason.\" + Guid.NewGuid()", runner, StringComparison.Ordinal);
        Assert.Contains("^Shellmason\\\\.[0-9a-fA-F]{32}$", host, StringComparison.Ordinal);
        Assert.Contains("<AssemblyName>Shellmason.Core</AssemblyName>", Read("src/Shellmason.Core/Shellmason.Core.csproj"), StringComparison.Ordinal);
        Assert.Contains("<AssemblyName>Shellmason.PowerShell</AssemblyName>", Read("src/Shellmason.PowerShell/Shellmason.PowerShell.csproj"), StringComparison.Ordinal);
        Assert.Contains("<AssemblyName>Shellmason.ElevatedHost</AssemblyName>", Read("src/Shellmason.ElevatedHost/Shellmason.ElevatedHost.csproj"), StringComparison.Ordinal);
        Assert.Contains("Shellmason.ElevatedHost.exe", build, StringComparison.Ordinal);
        Assert.DoesNotContain("PsGuiBuilder.ElevatedHost.exe", build, StringComparison.Ordinal);
        Assert.Contains("PsGuiBuilder.installed", build, StringComparison.Ordinal);
        Assert.Contains("dotnet test Shellmason.sln", Read(".github/workflows/ci.yml"), StringComparison.Ordinal);

        var root = Path.Combine(Path.GetTempPath(), "shellmason-upgrade-" + Guid.NewGuid().ToString("N"));
        var keep = new[]
        {
            "Shellmason.exe",
            "Shellmason.dll",
            "Shellmason.deps.json",
            "Shellmason.runtimeconfig.json",
            "Shellmason.Core.dll",
            "Shellmason.PowerShell.dll",
            "PsGuiBuilder.installed",
            "command-tree.json",
            Path.Combine("elevated-host", "Shellmason.ElevatedHost.exe"),
            Path.Combine("elevated-host", "Shellmason.ElevatedHost.dll"),
            Path.Combine("elevated-host", "Shellmason.ElevatedHost.deps.json"),
            Path.Combine("elevated-host", "Shellmason.ElevatedHost.runtimeconfig.json"),
            Path.Combine("elevated-host", "Shellmason.Core.dll"),
        };

        try
        {
            foreach (var name in removed.Concat(keep))
            {
                var path = Path.Combine(root, name.Replace('\\', Path.DirectorySeparatorChar));
                var directory = Path.GetDirectoryName(path);
                if (!string.IsNullOrEmpty(directory))
                    Directory.CreateDirectory(directory);
                File.WriteAllText(path, "bin");
            }

            Assert.True(File.Exists(Path.Combine(root, "PsGuiBuilder.exe")));
            foreach (var line in setup.Split('\n'))
            {
                const string marker = "DeleteFile(ExpandConstant('{app}\\";
                var trimmed = line.Trim();
                if (!trimmed.StartsWith(marker, StringComparison.Ordinal) || !trimmed.EndsWith("'));", StringComparison.Ordinal))
                    continue;

                var relative = trimmed[marker.Length..^"'));".Length].Replace('\\', Path.DirectorySeparatorChar);
                var path = Path.Combine(root, relative);
                if (File.Exists(path))
                    File.Delete(path);
            }

            foreach (var name in removed)
            {
                Assert.False(
                    File.Exists(Path.Combine(root, name.Replace('\\', Path.DirectorySeparatorChar))),
                    name);
            }

            foreach (var name in keep)
            {
                Assert.True(
                    File.Exists(Path.Combine(root, name.Replace('\\', Path.DirectorySeparatorChar))),
                    name);
            }

            Assert.True(File.Exists(Path.Combine(root, "elevated-host", "Shellmason.ElevatedHost.exe")));
        }
        finally
        {
            if (Directory.Exists(root))
                Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public void Workflow_artifacts_expire_after_seven_days_and_cleanup_leaves_releases_alone()
    {
        Assert.Contains("cleanup-artifacts.yml", Read("README.md"), StringComparison.Ordinal);
        Assert.Contains("## Unreleased / maintenance", Read("CHANGELOG.md"), StringComparison.Ordinal);

        var ci = Read(".github/workflows/ci.yml").Replace("\r\n", "\n", StringComparison.Ordinal);
        var cleanup = Read(".github/workflows/cleanup-artifacts.yml").Replace("\r\n", "\n", StringComparison.Ordinal);
        Assert.True(Count(ci, "uses: actions/upload-artifact@") > 0);
        Assert.Equal(1, Count(ci, "retention-days: 7"));
        Assert.Equal(1, Count(ci, "retention-days: 3"));
        Assert.Contains("name: Shellmason-Setup-BADMANIFEST-TEST", ci, StringComparison.Ordinal);
        Assert.Equal(Count(ci, "uses: actions/upload-artifact@"), Count(ci, "retention-days:"));
        Assert.Contains("permissions:\n  actions: write\n", cleanup, StringComparison.Ordinal);
        Assert.DoesNotContain("contents:", cleanup, StringComparison.Ordinal);
        Assert.DoesNotContain("pull-requests:", cleanup, StringComparison.Ordinal);
        Assert.DoesNotContain("id-token:", cleanup, StringComparison.Ordinal);
        Assert.Contains("workflow_dispatch:", cleanup, StringComparison.Ordinal);
        Assert.Contains("default: 7", cleanup, StringComparison.Ordinal);
        Assert.Contains("schedule:", cleanup, StringComparison.Ordinal);
        Assert.Contains("listArtifactsForRepo", cleanup, StringComparison.Ordinal);
        Assert.Contains("deleteArtifact", cleanup, StringComparison.Ordinal);
        Assert.Equal(2, Count(cleanup, "github.rest."));
        Assert.Equal(1, Count(cleanup, "listArtifactsForRepo"));
        Assert.Equal(1, Count(cleanup, "deleteArtifact"));
        Assert.DoesNotContain("deleteWorkflowRun", cleanup, StringComparison.Ordinal);
        Assert.DoesNotContain("deleteRelease", cleanup, StringComparison.Ordinal);
        Assert.DoesNotContain("/releases", cleanup, StringComparison.Ordinal);
        Assert.DoesNotContain("actions/caches", cleanup, StringComparison.Ordinal);
        Assert.DoesNotContain("git/refs", cleanup, StringComparison.Ordinal);
    }

    private static int Count(string text, string value)
    {
        var count = 0;
        var index = 0;
        while ((index = text.IndexOf(value, index, StringComparison.Ordinal)) >= 0)
        {
            count++;
            index += value.Length;
        }

        return count;
    }
}
