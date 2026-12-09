// Personal project by Thomas Schueler.
// Developed on personal time using personal equipment.
// Not related to any employment.

using PsGuiBuilder.Tests.Support;

namespace PsGuiBuilder.Tests;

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
        Assert.Contains("InfoBeforeFile={#RepoRoot}\\OWNERSHIP.md", Read("installer/PsGuiBuilder.iss"), StringComparison.Ordinal);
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
            "src/PsGuiBuilder.Core/Updates/UpdateRelease.cs",
            "src/PsGuiBuilder/PsGuiBuilder.csproj",
            "installer/PsGuiBuilder.iss",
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
        Assert.Contains("<AssemblyName>Shellmason</AssemblyName>", Read("src/PsGuiBuilder/PsGuiBuilder.csproj"), StringComparison.Ordinal);

        var setup = Read("installer/PsGuiBuilder.iss");
        Assert.Contains("OutputBaseFilename=Shellmason-Setup-{#AppVersion}", setup, StringComparison.Ordinal);
        Assert.Contains("{app}\\Shellmason.exe", setup, StringComparison.Ordinal);
        Assert.Contains("{app}\\PsGuiBuilder.exe", setup, StringComparison.Ordinal);
        Assert.Contains("AppId={{E4B7C2A1-9F30-4D6E-8A12-5C7B9E0D3F48}", setup, StringComparison.Ordinal);

        Assert.Equal("https://api.github.com/repos/T2112/Shellmason/releases/latest", PsGuiBuilder.Core.Updates.UpdateRelease.LatestReleaseUrl);
        Assert.Equal("https://github.com/T2112/Shellmason/releases/latest", PsGuiBuilder.Core.Updates.UpdateRelease.ReleasesPageUrl);
        Assert.Equal("Shellmason-Setup-0.4.0.exe", PsGuiBuilder.Core.Updates.UpdateRelease.InstallerName("0.4.0"));
    }

    [Fact]
    public void Workflow_artifacts_expire_after_seven_days_and_cleanup_leaves_releases_alone()
    {
        Assert.Contains("cleanup-artifacts.yml", Read("README.md"), StringComparison.Ordinal);
        Assert.Contains("## Unreleased / maintenance", Read("CHANGELOG.md"), StringComparison.Ordinal);

        var ci = Read(".github/workflows/ci.yml").Replace("\r\n", "\n", StringComparison.Ordinal);
        var cleanup = Read(".github/workflows/cleanup-artifacts.yml").Replace("\r\n", "\n", StringComparison.Ordinal);
        Assert.True(Count(ci, "uses: actions/upload-artifact@") > 0);
        Assert.Equal(Count(ci, "uses: actions/upload-artifact@"), Count(ci, "retention-days: 7"));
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
