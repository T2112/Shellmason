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
        Assert.Equal("0.5.1", version);
        Assert.DoesNotContain("## Unreleased", changelog, StringComparison.Ordinal);
        var release = Changelog.Section(changelog, version);
        Assert.NotNull(release);
        Assert.Contains("Shellmason.ElevatedHost.exe", release, StringComparison.Ordinal);
        Assert.Contains("C:\\Program Files\\PsGuiBuilder", release, StringComparison.Ordinal);
        Assert.Contains("does not add a second one", release, StringComparison.Ordinal);
        Assert.Contains("PsGuiBuilder.ElevatedHost.exe", release, StringComparison.Ordinal);
        Assert.Contains("PsGuiBuilder.installed", release, StringComparison.Ordinal);
        Assert.Contains("%APPDATA%\\PsGuiBuilder", release, StringComparison.Ordinal);
        Assert.Contains("`PSGUIBUILDER_SHELL` is still read when `SHELLMASON_SHELL` is not set.", release, StringComparison.Ordinal);
        Assert.Contains("Shellmason-Setup-<version>.exe", release, StringComparison.Ordinal);
        Assert.Contains("0.3.0 and 0.4.0 can install this update from inside the app", release, StringComparison.Ordinal);
        Assert.Contains("That folder name is cosmetic.", release, StringComparison.Ordinal);
        Assert.Contains("taskbar pin", release, StringComparison.Ordinal);
        Assert.Contains("pinned again to `Shellmason.exe`", release, StringComparison.Ordinal);
        Assert.Contains("do not create a named mutex", release, StringComparison.Ordinal);
        Assert.Contains("elevated host", release, StringComparison.Ordinal);
        Assert.Contains("%APPDATA%\\Shellmason\\setup.log", release, StringComparison.Ordinal);
        Assert.Contains("%TEMP%\\Shellmason-setup.log", release, StringComparison.Ordinal);
        Assert.Contains("A silent update that stops starts the previous program again, unless that program is still running", release, StringComparison.Ordinal);
        Assert.Contains("An update you run yourself starts the previous program again only when this run closed it.", release, StringComparison.Ordinal);
        Assert.Contains("Shellmason 0.5.1 and later also show the reason in the window.", release, StringComparison.Ordinal);
        Assert.Contains("Shellmason 0.3.0 and 0.4.0 reopen with no notice.", release, StringComparison.Ordinal);
        Assert.DoesNotContain("ps-gui-builder", release, StringComparison.OrdinalIgnoreCase);

        var notes = Changelog.ReleaseNotes(changelog, version);
        Assert.NotNull(notes);
        Assert.EndsWith(Changelog.OwnershipNote, notes, StringComparison.Ordinal);
        Assert.Contains("## 0.5.1", notes, StringComparison.Ordinal);
        Assert.DoesNotContain("## 0.5.0", notes, StringComparison.Ordinal);
        Assert.DoesNotContain("## Unreleased", notes, StringComparison.Ordinal);
        var prompt = Changelog.ForPrompt(notes, version);
        Assert.Contains("C:\\Program Files\\PsGuiBuilder", prompt, StringComparison.Ordinal);
        Assert.Contains("Shellmason.ElevatedHost.exe", prompt, StringComparison.Ordinal);
        Assert.Contains(Changelog.OwnershipNote, prompt, StringComparison.Ordinal);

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
