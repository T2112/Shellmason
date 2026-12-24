// Personal project by Thomas Schueler.
// Developed on personal time using personal equipment.
// Not related to any employment.

using Shellmason.Core.Updates;
using Shellmason.Tests.Support;

namespace Shellmason.Tests;

public class ChangelogTests
{
    private static string ChangelogText() =>
        File.ReadAllText(Path.Combine(Path.GetDirectoryName(Repo.CommandTreePath())!, "CHANGELOG.md"));

    [Fact]
    public void History_sections_match_the_shipped_versions()
    {
        var changelog = ChangelogText();
        var version = File.ReadAllText(Path.Combine(Path.GetDirectoryName(Repo.CommandTreePath())!, "VERSION")).Trim();
        Assert.Equal("0.5.3", version);
        Assert.Contains("## Unreleased / maintenance", changelog, StringComparison.Ordinal);
        var release = Changelog.Section(changelog, version);
        Assert.NotNull(release);
        Assert.Contains("puts the previous program files back from a backup", release, StringComparison.Ordinal);
        Assert.Contains("not as administrator", release, StringComparison.Ordinal);
        Assert.Contains("/RELAUNCH", release, StringComparison.Ordinal);
        Assert.Contains("0.3.0, 0.4.0, and 0.5.0 download there, pass `/CLOSEAPPLICATIONS`", release, StringComparison.Ordinal);
        Assert.Contains("%TEMP%\\Shellmason-update-<id>", release, StringComparison.Ordinal);
        Assert.Contains("%ProgramFiles%\\Shellmason.upgrade-backup", release, StringComparison.Ordinal);
        Assert.Contains("does not restore a backup left in `%ProgramData%\\Shellmason\\upgrade-backup`", release, StringComparison.Ordinal);
        Assert.Contains("the previous program is not started", release, StringComparison.Ordinal);
        Assert.Contains("not any folder named Temp", release, StringComparison.Ordinal);
        Assert.Contains("using that user's SID", release, StringComparison.Ordinal);
        Assert.Contains("setup exits with code 1", release, StringComparison.Ordinal);
        Assert.Contains("/SUPPRESSMSGBOXES", release, StringComparison.Ordinal);
        Assert.Contains("does not show a window", release, StringComparison.Ordinal);
        Assert.Contains("%ProgramData%\\Shellmason\\logs\\setup-<timestamp>-<id>.log", release, StringComparison.Ordinal);
        Assert.Contains("exits with code 7", release, StringComparison.Ordinal);
        Assert.Contains("A file you added under the install folder is left in place.", release, StringComparison.Ordinal);
        Assert.Contains("The backup is deleted only after the cleanup succeeds.", release, StringComparison.Ordinal);
        Assert.Contains("That cleanup runs before setup chooses its exit code.", release, StringComparison.Ordinal);
        Assert.Contains("starts the program that matches the restored version", release, StringComparison.Ordinal);
        Assert.Contains("or if Everyone can", release, StringComparison.Ordinal);
        Assert.Contains("names the setup log", release, StringComparison.Ordinal);
        Assert.Contains("--no-update-check", release, StringComparison.Ordinal);
        Assert.Contains("installed 0.5.3", release, StringComparison.Ordinal);
        Assert.Contains("Users or Authenticated Users can create files in Program Files", release, StringComparison.Ordinal);
        Assert.Contains("matches the manifest shipped with setup", release, StringComparison.Ordinal);
        Assert.Contains("exits with code 5, the same code as a copy that was aborted", release, StringComparison.Ordinal);
        Assert.Contains("points the shortcuts at the restored program", release, StringComparison.Ordinal);
        Assert.Contains("An interactive install shows that notice once.", release, StringComparison.Ordinal);
        Assert.Contains("will be put back", release, StringComparison.Ordinal);
        Assert.Contains("Reinstall Shellmason from the setup file by hand.", release, StringComparison.Ordinal);
        Assert.Contains("If the backup folder cannot be removed", release, StringComparison.Ordinal);
        Assert.Contains("Shortcuts and the uninstall registry entry are not in the backup.", release, StringComparison.Ordinal);
        Assert.Contains("shown only when this run closed the program", release, StringComparison.Ordinal);
        Assert.Contains("publish folder", release, StringComparison.Ordinal);
        Assert.Contains("Shellmason-Setup-<version>.exe", release, StringComparison.Ordinal);
        Assert.DoesNotContain("ps-gui-builder", release, StringComparison.OrdinalIgnoreCase);

        var notes = Changelog.ReleaseNotes(changelog, version);
        Assert.NotNull(notes);
        Assert.EndsWith(Changelog.OwnershipNote, notes, StringComparison.Ordinal);
        Assert.Contains("## 0.5.3", notes, StringComparison.Ordinal);
        Assert.DoesNotContain("## 0.5.2", notes, StringComparison.Ordinal);
        Assert.DoesNotContain("## Unreleased", notes, StringComparison.Ordinal);
        var prompt = Changelog.ForPrompt(notes, version);
        Assert.Contains("previous program files", prompt, StringComparison.Ordinal);
        Assert.Contains("not as administrator", prompt, StringComparison.Ordinal);
        Assert.Contains(Changelog.OwnershipNote, prompt, StringComparison.Ordinal);

        var shipped = Changelog.Section(changelog, "0.5.2");
        Assert.NotNull(shipped);
        Assert.Contains("no longer deletes `PsGuiBuilder.exe` before the new files are committed", shipped, StringComparison.Ordinal);
        Assert.Contains("Launch Shellmason", shipped, StringComparison.Ordinal);
        Assert.Contains("`unins000.dat` stays", shipped, StringComparison.Ordinal);

        var prior = Changelog.Section(changelog, "0.5.1");
        Assert.NotNull(prior);
        Assert.Contains("Shellmason.ElevatedHost.exe", prior, StringComparison.Ordinal);
        Assert.Contains("C:\\Program Files\\PsGuiBuilder", prior, StringComparison.Ordinal);
        Assert.Contains("does not add a second one", prior, StringComparison.Ordinal);
        Assert.Contains("%APPDATA%\\Shellmason\\setup.log", prior, StringComparison.Ordinal);
        Assert.Contains("%TEMP%\\Shellmason-setup.log", prior, StringComparison.Ordinal);
        Assert.Contains("Shellmason 0.5.1 and later also show the reason in the window.", prior, StringComparison.Ordinal);
        Assert.Contains("Shellmason 0.3.0 and 0.4.0 reopen with no notice.", prior, StringComparison.Ordinal);

        var previous = Changelog.Section(changelog, "0.5.0");
        Assert.NotNull(previous);
        Assert.Contains("fail closed", previous, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("The installers are not code-signed.", previous, StringComparison.Ordinal);
        Assert.Contains("proves the download is intact, not who made it", previous, StringComparison.Ordinal);
        Assert.Contains("still have the old updater", previous, StringComparison.Ordinal);
        Assert.Contains("checksum protection starts working only after they install 0.5.0", previous, StringComparison.Ordinal);
        Assert.Contains("through the old updater or a manual install", previous, StringComparison.Ordinal);
        Assert.Contains("`SHELLMASON_SHELL`", previous, StringComparison.Ordinal);
        Assert.Contains("`PSGUIBUILDER_SHELL` is still read when `SHELLMASON_SHELL` is not set.", previous, StringComparison.Ordinal);
        Assert.Contains("`HKCU:\\Software\\Shellmason`", previous, StringComparison.Ordinal);
        Assert.Contains("`Shellmason-<guid>.ps1`", previous, StringComparison.Ordinal);

        var rename = Changelog.Section(changelog, "0.4.0");
        Assert.NotNull(rename);
        Assert.Contains("Shellmason.exe", rename, StringComparison.Ordinal);
        Assert.Contains("Shellmason-Setup-<version>.exe", rename, StringComparison.Ordinal);
        Assert.Contains("%APPDATA%\\Shellmason", rename, StringComparison.Ordinal);
        Assert.Contains("%APPDATA%\\PsGuiBuilder", rename, StringComparison.Ordinal);
        Assert.Contains("https://github.com/T2112/Shellmason", rename, StringComparison.Ordinal);
        Assert.DoesNotContain("ps-gui-builder", rename, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("SHELLMASON_SHELL", rename, StringComparison.Ordinal);
        Assert.Contains("`PSGUIBUILDER_SHELL` is unchanged.", rename, StringComparison.Ordinal);

        var current = Changelog.Section(changelog, "0.3.0");
        var icon = Changelog.Section(changelog, "v0.2.0");
        var first = Changelog.Section(changelog, "0.1.0");

        Assert.Contains("Shellmason", current, StringComparison.Ordinal);
        Assert.Contains("Get-Module -ListAvailable", current, StringComparison.Ordinal);
        Assert.Contains("no token", current, StringComparison.Ordinal);
        Assert.Contains("115 commands", current, StringComparison.Ordinal);
        Assert.DoesNotContain("86 commands", current, StringComparison.Ordinal);

        Assert.Contains("app icon", icon, StringComparison.Ordinal);
        Assert.Contains("15 categories and 86 commands", icon, StringComparison.Ordinal);
        Assert.Contains("Load new default commands", icon, StringComparison.Ordinal);
        Assert.DoesNotContain("Shellmason-Setup", icon, StringComparison.Ordinal);

        Assert.Contains("credential dialog", first, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("self-contained win-x64", first, StringComparison.Ordinal);
        Assert.Null(Changelog.Section(changelog, "0.9.0"));
        Assert.Null(Changelog.ReleaseNotes(changelog, "9.9.9"));
        Assert.DoesNotContain("Unreleased", release, StringComparison.Ordinal);
        Assert.DoesNotContain("Unreleased", notes, StringComparison.Ordinal);
        Assert.Null(Changelog.Section(changelog, "Unreleased"));
    }

    [Fact]
    public void Release_notes_are_the_section_plus_the_ownership_note()
    {
        var notes = Changelog.ReleaseNotes(ChangelogText(), "0.3.0");
        Assert.NotNull(notes);
        Assert.EndsWith(Changelog.OwnershipNote, notes, StringComparison.Ordinal);
        Assert.Contains("## 0.3.0", notes, StringComparison.Ordinal);
        Assert.DoesNotContain("## 0.2.0", notes, StringComparison.Ordinal);

        var prompt = Changelog.ForPrompt(notes, "0.3.0");
        Assert.Contains("115 commands", prompt, StringComparison.Ordinal);
        Assert.Contains(Changelog.OwnershipNote, prompt, StringComparison.Ordinal);
        Assert.Equal("No release notes were published.", Changelog.ForPrompt("  ", "0.3.0"));
    }

    [Fact]
    public void Release_workflow_fails_when_the_changelog_section_is_missing()
    {
        var root = Path.GetDirectoryName(Repo.CommandTreePath())!;
        var workflow = File.ReadAllText(Path.Combine(root, ".github", "workflows", "ci.yml"));
        var script = File.ReadAllText(Path.Combine(root, "scripts", "New-ReleaseNotes.ps1"));

        Assert.Contains("./scripts/New-ReleaseNotes.ps1", workflow, StringComparison.Ordinal);
        Assert.Contains("CHANGELOG.md has no section for $version. The release was not published.", workflow, StringComparison.Ordinal);
        Assert.Contains("CHANGELOG.md has no section for $version. The release was not published.", script, StringComparison.Ordinal);
        Assert.Contains(Changelog.OwnershipNote, script, StringComparison.Ordinal);
        Assert.Contains("--notes-file $notesFile", workflow, StringComparison.Ordinal);
        Assert.DoesNotContain("gh release", script, StringComparison.Ordinal);
    }
}
