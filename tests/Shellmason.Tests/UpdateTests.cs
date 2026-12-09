// Personal project by Thomas Schueler.
// Developed on personal time using personal equipment.
// Not related to any employment.

using System.Net;
using Shellmason.Core.Updates;
using Shellmason.Tests.Support;

namespace Shellmason.Tests;

public class UpdateTests
{
    [Fact]
    public void Versions_compare_numerically_and_ignore_a_build_suffix()
    {
        Assert.True(UpdateVersion.Parse("1.10.0") > UpdateVersion.Parse("1.9.0"));
        Assert.Equal(0, UpdateVersion.Parse("0.3.0").CompareTo(UpdateVersion.Parse("v0.3.0.0")));
        Assert.True(UpdateVersion.Parse("1.0.0-beta") < UpdateVersion.Parse("1.0.0"));
        Assert.Equal("0.3.0", UpdateVersion.PublishedText("0.3.0+abc"));
    }

    [Fact]
    public void Release_offers_the_shellmason_installer_without_a_token()
    {
        var headers = UpdateRelease.Headers("0.3.0");
        Assert.Equal("Shellmason/0.3.0", headers["User-Agent"]);
        Assert.DoesNotContain(headers.Keys, key => key.Equals("Authorization", StringComparison.OrdinalIgnoreCase));

        var status = UpdateRelease.Parse(ReleaseJson("0.4.0"), "0.3.0", skipped: null, installed: true);
        Assert.True(status.Newer);
        Assert.True(status.CanInstall);
        Assert.Equal("Shellmason-Setup-0.4.0.exe", status.AssetName);
        Assert.Equal(UpdatePromptKind.Prompt, UpdateRelease.PromptKind(status, manual: false));

        var skipped = UpdateRelease.Parse(ReleaseJson("0.4.0"), "0.3.0", skipped: "0.4.0", installed: true);
        Assert.Equal(UpdatePromptKind.Quiet, UpdateRelease.PromptKind(skipped, manual: false));
        Assert.Equal(UpdatePromptKind.Prompt, UpdateRelease.PromptKind(skipped, manual: true));

        var current = UpdateRelease.Parse(ReleaseJson("0.3.0"), "0.3.0", skipped: null, installed: true);
        Assert.Equal(UpdatePromptKind.Quiet, UpdateRelease.PromptKind(current, manual: false));
        Assert.Equal(UpdatePromptKind.Current, UpdateRelease.PromptKind(current, manual: true));

        var source = UpdateRelease.Parse(ReleaseJson("0.4.0"), "0.3.0", skipped: null, installed: false);
        Assert.False(source.CanInstall);
        Assert.Null(source.Error);
        Assert.Equal(UpdatePromptKind.Prompt, UpdateRelease.PromptKind(source, manual: false));
    }

    [Fact]
    public void Draft_and_missing_installer_are_not_offered()
    {
        var draft = Assert.Throws<UpdateCheckException>(() => UpdateRelease.Parse(
            ReleaseJson("0.4.0", draft: true),
            "0.3.0",
            skipped: null,
            installed: true));
        Assert.Contains("draft", draft.Message, StringComparison.OrdinalIgnoreCase);

        var missing = UpdateRelease.Parse(ReleaseJson("0.4.0", includeAsset: false), "0.3.0", skipped: null, installed: true);
        Assert.False(missing.CanInstall);
        Assert.Contains("Shellmason-Setup-0.4.0.exe", missing.Error, StringComparison.Ordinal);
        Assert.Equal(UpdatePromptKind.Quiet, UpdateRelease.PromptKind(missing, manual: false));
        Assert.Equal(UpdatePromptKind.Error, UpdateRelease.PromptKind(missing, manual: true));
    }

    [Fact]
    public async Task Check_sends_no_authorization_header()
    {
        var handler = new ScriptedHandler(_ => JsonResponse(ReleaseJson("0.4.0")));
        using var client = new GitHubUpdateClient(handler, "0.3.0");
        var status = await client.CheckAsync("0.3.0", skipped: null, installed: true, CancellationToken.None);
        Assert.True(status.Newer);
        Assert.Null(handler.Authorization);
        Assert.Equal("Shellmason/0.3.0", handler.UserAgent);
    }

    [Fact]
    public async Task Download_checks_size_and_checksum_and_refuses_another_host()
    {
        var body = "installer-bytes"u8.ToArray();
        var hash = Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(body)).ToLowerInvariant();
        var handler = new ScriptedHandler(request =>
        {
            var url = request.RequestUri!.AbsoluteUri;
            if (url.EndsWith(".sha256", StringComparison.Ordinal))
                return Text(hash + "  Shellmason-Setup-0.4.0.exe\n");

            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new ByteArrayContent(body)
            };
        });
        using var client = new GitHubUpdateClient(handler, "0.3.0");
        var status = UpdateRelease.Parse(ReleaseJson("0.4.0", size: body.Length), "0.3.0", skipped: null, installed: true);
        var root = Path.Combine(Path.GetTempPath(), "shellmason-update-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(root);
        try
        {
            using var verified = await client.DownloadAsync(status, Path.Combine(root, status.AssetName!), null, CancellationToken.None);
            Assert.Equal(body.Length, new FileInfo(verified.Path).Length);
            verified.Reconfirm();
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }

        Assert.False(UpdateUrls.IsGitHub("http://github.com/T2112/Shellmason/releases/download/v0.4.0/Shellmason-Setup-0.4.0.exe"));
        Assert.False(UpdateUrls.IsGitHub("https://example.com/Shellmason-Setup-0.4.0.exe"));
        Assert.Equal(UpdateInstaller.SilentFlags, UpdateInstaller.Arguments(Path.Combine("C:", "logs", "setup.log")).Take(UpdateInstaller.SilentFlags.Length));
        var spaced = UpdateInstaller.Arguments(@"C:\Program Files\Shellmason\setup.log");
        Assert.Equal("/LOG=\"C:\\Program Files\\Shellmason\\setup.log\"", spaced[^2]);
        Assert.Equal("/RELAUNCH", spaced[^1]);
        Assert.Equal(
            Path.Combine("C:", "Users", "me", "AppData", "Roaming", "Shellmason", "setup.log"),
            UpdateInstaller.LogFile(Path.Combine("C:", "Users", "me", "AppData", "Roaming"), Path.GetTempPath()));
        Assert.Equal(
            Path.Combine(Path.GetTempPath(), "Shellmason-setup.log"),
            UpdateInstaller.LogFile(null, Path.GetTempPath()));
        Assert.True(UpdateAbortNotice.TryGetLogPath(new[] { "--update-aborted", @"C:\temp\setup.log" }, out var abortLog));
        Assert.Equal(@"C:\temp\setup.log", abortLog);
        Assert.Contains(
            "did not change the installed files",
            UpdateAbortNotice.Notice("2026-01-01 note\r\nSetup did not change the installed files.\r\n"),
            StringComparison.Ordinal);
        Assert.Contains("opened again", UpdateAbortNotice.Notice(null), StringComparison.Ordinal);
    }

    [Fact]
    public async Task Matching_checksum_proceeds()
    {
        var body = "installer-bytes"u8.ToArray();
        var hash = HashOf(body);
        using var log = new LogCapture();
        var root = TempDirectory();
        try
        {
            using var client = Client(request => ChecksumOrInstaller(request, hash, body));
            var status = Release("0.4.0", body.Length);
            using var verified = await client.DownloadAsync(status, Path.Combine(root, status.AssetName!), null, CancellationToken.None);
            verified.Reconfirm();
            Assert.Equal(hash, UpdateChecksum.File(verified.Path));
            Assert.DoesNotContain("blocked", log.Text, StringComparison.OrdinalIgnoreCase);
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Mismatched_checksum_stops()
    {
        var body = "installer-bytes"u8.ToArray();
        var wrong = new string('0', 64);
        using var log = new LogCapture();
        var root = TempDirectory();
        try
        {
            using var client = Client(request => ChecksumOrInstaller(request, wrong, body));
            var status = Release("0.4.0", body.Length);
            var destination = Path.Combine(root, status.AssetName!);
            var ex = await Assert.ThrowsAsync<UpdateVerificationException>(() =>
                client.DownloadAsync(status, destination, null, CancellationToken.None));
            AssertBlocked(ex, log, "does not match");
            Assert.DoesNotContain(wrong, ex.Message, StringComparison.OrdinalIgnoreCase);
            Assert.Contains(wrong, log.Text, StringComparison.OrdinalIgnoreCase);
            AssertNoDownload(destination);
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Missing_checksum_stops()
    {
        var body = "installer-bytes"u8.ToArray();
        using var log = new LogCapture();
        var root = TempDirectory();
        var calls = 0;
        try
        {
            using var client = Client(_ =>
            {
                calls++;
                return Bytes(body);
            });
            var status = Release("0.4.0", body.Length, includeChecksum: false);
            Assert.Null(status.ChecksumUrl);
            var destination = Path.Combine(root, status.AssetName!);
            var ex = await Assert.ThrowsAsync<UpdateVerificationException>(() =>
                client.DownloadAsync(status, destination, null, CancellationToken.None));
            AssertBlocked(ex, log, "missing");
            Assert.Equal(0, calls);
            AssertNoDownload(destination);

            var loose = Path.Combine(root, "loose.exe");
            File.WriteAllBytes(loose, body);
            var direct = Assert.Throws<UpdateVerificationException>(() => UpdateChecksum.Verify(loose, body.Length, " "));
            Assert.Contains("missing", direct.Reason, StringComparison.OrdinalIgnoreCase);
            Assert.Equal(UpdateVerificationException.BlockedMessage, direct.Message);
            Assert.True(File.Exists(loose));
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Malformed_checksum_stops()
    {
        var body = "installer-bytes"u8.ToArray();
        using var log = new LogCapture();
        var root = TempDirectory();
        try
        {
            using var client = Client(request =>
            {
                if (request.RequestUri!.AbsoluteUri.EndsWith(".sha256", StringComparison.Ordinal))
                    return Text("sha256: not-a-digest\n");

                return Bytes(body);
            });
            var status = Release("0.4.0", body.Length);
            var destination = Path.Combine(root, status.AssetName!);
            var ex = await Assert.ThrowsAsync<UpdateVerificationException>(() =>
                client.DownloadAsync(status, destination, null, CancellationToken.None));
            AssertBlocked(ex, log, "could not be parsed");
            Assert.Contains("not a SHA-256", ex.Reason, StringComparison.OrdinalIgnoreCase);
            AssertNoDownload(destination);
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Checksum_fetch_failure_stops()
    {
        var body = "installer-bytes"u8.ToArray();
        using var log = new LogCapture();
        var root = TempDirectory();
        try
        {
            using var client = Client(request =>
            {
                if (request.RequestUri!.AbsoluteUri.EndsWith(".sha256", StringComparison.Ordinal))
                {
                    return new HttpResponseMessage(HttpStatusCode.BadGateway)
                    {
                        Content = new StringContent("unavailable")
                    };
                }

                return Bytes(body);
            });
            var status = Release("0.4.0", body.Length);
            var destination = Path.Combine(root, status.AssetName!);
            var ex = await Assert.ThrowsAsync<UpdateVerificationException>(() =>
                client.DownloadAsync(status, destination, null, CancellationToken.None));
            AssertBlocked(ex, log, "could not be fetched");
            Assert.Contains("502", ex.Reason, StringComparison.Ordinal);
            AssertNoDownload(destination);
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Unverified_file_is_removed()
    {
        var body = "installer-bytes"u8.ToArray();
        var wrong = new string('a', 64);
        var root = TempDirectory();
        try
        {
            var status = Release("0.4.0", body.Length);
            var destination = Path.Combine(root, status.AssetName!);
            var sawFile = false;
            using var client = Client(request =>
            {
                if (request.RequestUri!.AbsoluteUri.EndsWith(".sha256", StringComparison.Ordinal))
                {
                    sawFile = File.Exists(destination);
                    return Text(wrong + "  " + status.AssetName + "\n");
                }

                return Bytes(body);
            });
            await Assert.ThrowsAsync<UpdateVerificationException>(() =>
                client.DownloadAsync(status, destination, null, CancellationToken.None));
            Assert.True(sawFile);
            AssertNoDownload(destination);
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Checksum_accepts_crlf_and_uppercase()
    {
        var body = "installer-bytes"u8.ToArray();
        var hash = HashOf(body);
        var published = hash.ToUpperInvariant() + "  Shellmason-Setup-0.4.0.exe\r\n";
        Assert.Equal(hash, UpdateChecksum.Parse(published));
        Assert.Equal(hash, UpdateChecksum.Parse(hash.ToUpperInvariant() + "\r\n"));
        var root = TempDirectory();
        try
        {
            using var client = Client(request =>
            {
                if (request.RequestUri!.AbsoluteUri.EndsWith(".sha256", StringComparison.Ordinal))
                    return Text(published);

                return Bytes(body);
            });
            var status = Release("0.4.0", body.Length);
            using var verified = await client.DownloadAsync(status, Path.Combine(root, status.AssetName!), null, CancellationToken.None);
            verified.Reconfirm();
            Assert.Equal(hash, UpdateChecksum.File(verified.Path));
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Checksum_network_exception_stops()
    {
        var body = "installer-bytes"u8.ToArray();
        using var log = new LogCapture();
        var root = TempDirectory();
        try
        {
            using var client = Client(request =>
            {
                if (request.RequestUri!.AbsoluteUri.EndsWith(".sha256", StringComparison.Ordinal))
                    throw new HttpRequestException("The checksum host was unreachable.");

                return Bytes(body);
            });
            var status = Release("0.4.0", body.Length);
            var destination = Path.Combine(root, status.AssetName!);
            var ex = await Assert.ThrowsAsync<UpdateVerificationException>(() =>
                client.DownloadAsync(status, destination, null, CancellationToken.None));
            AssertBlocked(ex, log, "could not be fetched");
            Assert.Contains("unreachable", ex.Reason, StringComparison.OrdinalIgnoreCase);
            AssertNoDownload(destination);
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Checksum_timeout_stops()
    {
        var body = "installer-bytes"u8.ToArray();
        var hash = HashOf(body);
        using var log = new LogCapture();
        var root = TempDirectory();
        try
        {
            using var client = Client(
                request => ChecksumOrInstaller(request, hash, body),
                checksumTimeout: TimeSpan.FromMilliseconds(200),
                stallChecksum: true);
            var status = Release("0.4.0", body.Length);
            var destination = Path.Combine(root, status.AssetName!);
            var ex = await Assert.ThrowsAsync<UpdateVerificationException>(() =>
                client.DownloadAsync(status, destination, null, CancellationToken.None));
            AssertBlocked(ex, log, "could not be fetched");
            AssertNoDownload(destination);
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Size_mismatch_is_logged_and_stops()
    {
        var body = "installer-bytes"u8.ToArray();
        var hash = HashOf(body);
        using var log = new LogCapture();
        var root = TempDirectory();
        try
        {
            using var client = Client(request => ChecksumOrInstaller(request, hash, body));
            var status = Release("0.4.0", body.Length + 9);
            var destination = Path.Combine(root, status.AssetName!);
            var ex = await Assert.ThrowsAnyAsync<UpdateCheckException>(() =>
                client.DownloadAsync(status, destination, null, CancellationToken.None));
            Assert.IsType<UpdateCheckException>(ex);
            Assert.Contains("Download is " + body.Length + " bytes", ex.Message, StringComparison.Ordinal);
            Assert.Contains("Download is " + body.Length + " bytes", log.Text, StringComparison.Ordinal);
            Assert.Contains((body.Length + 9).ToString(System.Globalization.CultureInfo.InvariantCulture), log.Text, StringComparison.Ordinal);
            AssertNoDownload(destination);
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Verified_installer_is_rechecked_before_it_can_be_launched()
    {
        var body = "installer-bytes"u8.ToArray();
        var hash = HashOf(body);
        var root = TempDirectory();
        try
        {
            using var client = Client(request => ChecksumOrInstaller(request, hash, body));
            var status = Release("0.4.0", body.Length);
            var destination = Path.Combine(root, status.AssetName!);
            var installer = await client.DownloadAsync(status, destination, null, CancellationToken.None);
            using (installer)
            {
                installer.Reconfirm();
                if (OperatingSystem.IsWindows())
                {
                    Assert.Throws<IOException>(() => File.WriteAllBytes(destination, "swapped-install"u8.ToArray()));
                    installer.Reconfirm();
                    Assert.Equal(hash, UpdateChecksum.File(destination));
                }
                else
                {
                    File.WriteAllBytes(destination, "swapped-install"u8.ToArray());
                    var ex = Assert.Throws<UpdateVerificationException>(() => installer.Reconfirm());
                    Assert.Contains("does not match", ex.Reason, StringComparison.OrdinalIgnoreCase);
                }
            }
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Reopen_failure_falls_back_to_a_read_only_open_and_rechecks()
    {
        var body = "installer-bytes"u8.ToArray();
        var hash = HashOf(body);
        using var log = new LogCapture();
        var root = TempDirectory();
        UpdateFileLock.SimulatedReopenError = 50;
        try
        {
            using var client = Client(request => ChecksumOrInstaller(request, hash, body));
            var status = Release("0.4.0", body.Length);
            var destination = Path.Combine(root, status.AssetName!);
            using var installer = await client.DownloadAsync(status, destination, null, CancellationToken.None);
            installer.Reconfirm();
            Assert.Contains("Win32 error 50", log.Text, StringComparison.Ordinal);
            Assert.Equal(hash, UpdateChecksum.File(destination));
            if (!OperatingSystem.IsWindows())
            {
                File.WriteAllBytes(destination, "swapped-install"u8.ToArray());
                var changed = Assert.Throws<UpdateVerificationException>(() => installer.Reconfirm());
                Assert.Contains("does not match", changed.Reason, StringComparison.OrdinalIgnoreCase);
                AssertNoDownload(destination);
            }
        }
        finally
        {
            UpdateFileLock.SimulatedReopenError = null;
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task Reopen_fallback_stops_when_the_read_only_open_fails()
    {
        var body = "installer-bytes"u8.ToArray();
        var hash = HashOf(body);
        using var log = new LogCapture();
        var root = TempDirectory();
        UpdateFileLock.SimulatedReopenError = 161;
        UpdateFileLock.BeforePathOpen = File.Delete;
        try
        {
            using var client = Client(request => ChecksumOrInstaller(request, hash, body));
            var status = Release("0.4.0", body.Length);
            var destination = Path.Combine(root, status.AssetName!);
            var ex = await Assert.ThrowsAsync<UpdateVerificationException>(() =>
                client.DownloadAsync(status, destination, null, CancellationToken.None));
            Assert.Contains("Win32 error 161", log.Text, StringComparison.Ordinal);
            Assert.Contains("read-only", ex.Reason, StringComparison.OrdinalIgnoreCase);
            AssertNoDownload(destination);
        }
        finally
        {
            UpdateFileLock.SimulatedReopenError = null;
            UpdateFileLock.BeforePathOpen = null;
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public void Update_folder_does_not_inherit_the_temp_directory_acl()
    {
        var folder = UpdateDownloadLocation.Create();
        try
        {
            Assert.True(Directory.Exists(folder));
            Assert.Contains("Shellmason-update-", folder, StringComparison.Ordinal);
            if (OperatingSystem.IsWindows())
                Assert.True(UpdateDownloadLocation.BlocksInheritedAccess(folder));
        }
        finally
        {
            Directory.Delete(folder, recursive: true);
        }
    }

    [Fact]
    public void Release_workflow_checks_the_checksum_before_publish()
    {
        var root = Path.GetDirectoryName(Repo.CommandTreePath())!;
        var workflow = File.ReadAllText(Path.Combine(root, ".github", "workflows", "ci.yml"));
        var build = File.ReadAllText(Path.Combine(root, "installer", "build.ps1"));
        var create = workflow.IndexOf("gh release create $tag", StringComparison.Ordinal);
        var guard = workflow.IndexOf("A release asset without a checksum is not published.", StringComparison.Ordinal);
        Assert.True(guard >= 0 && create > guard);
        Assert.DoesNotContain("A release asset without a checksum is not published.", workflow[create..], StringComparison.Ordinal);
        Assert.Contains("Shellmason-Setup-$version.exe.sha256", workflow, StringComparison.Ordinal);
        Assert.Contains("$setup.sha256", build, StringComparison.Ordinal);
    }

    [Fact]
    public void Skip_remembers_one_version_and_the_workflow_publishes_a_release()
    {
        var root = Path.Combine(Path.GetTempPath(), "shellmason-skip-" + Guid.NewGuid().ToString("N"));
        var path = UpdateSkipStore.PathFor(root);
        UpdateSkipStore.Save(path, "v0.4.0");
        Assert.Equal("0.4.0", UpdateSkipStore.Load(path));
        Assert.Contains("Shellmason", path, StringComparison.Ordinal);

        var workflow = File.ReadAllText(Path.Combine(Path.GetDirectoryName(Repo.CommandTreePath())!, ".github", "workflows", "ci.yml"));
        Assert.Contains("\"draft\":false", workflow, StringComparison.Ordinal);
        Assert.Contains("\"prerelease\":false", workflow, StringComparison.Ordinal);
        Assert.Contains("Shellmason-Setup-$version.exe", workflow, StringComparison.Ordinal);
        Assert.DoesNotContain("--draft", workflow, StringComparison.Ordinal);
    }

    private static UpdateStatus Release(string version, int size, bool includeChecksum = true) =>
        UpdateRelease.Parse(ReleaseJson(version, includeChecksum: includeChecksum, size: size), "0.3.0", skipped: null, installed: true);

    private static void AssertBlocked(UpdateVerificationException exception, LogCapture log, string reason)
    {
        Assert.Equal(UpdateVerificationException.BlockedMessage, exception.Message);
        Assert.StartsWith(UpdateVerificationException.PlainSentence, exception.Message, StringComparison.Ordinal);
        Assert.Contains(UpdateRelease.ReleasesPageUrl, exception.Message, StringComparison.Ordinal);
        Assert.Contains(reason, exception.Reason, StringComparison.OrdinalIgnoreCase);
        Assert.Contains(reason, log.Text, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("blocked because it could not be verified", log.Text, StringComparison.OrdinalIgnoreCase);
    }

    private static void AssertNoDownload(string destination) =>
        Assert.False(File.Exists(destination));

    private static string HashOf(byte[] body) =>
        Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(body)).ToLowerInvariant();

    private static string TempDirectory()
    {
        var root = Path.Combine(Path.GetTempPath(), "shellmason-update-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(root);
        return root;
    }

    private static GitHubUpdateClient Client(
        Func<HttpRequestMessage, HttpResponseMessage> respond,
        TimeSpan? checksumTimeout = null,
        bool stallChecksum = false) =>
        new(new ScriptedHandler(respond, stallChecksum), "0.3.0", checksumTimeout: checksumTimeout);

    private static HttpResponseMessage ChecksumOrInstaller(HttpRequestMessage request, string checksum, byte[] body)
    {
        if (request.RequestUri!.AbsoluteUri.EndsWith(".sha256", StringComparison.Ordinal))
            return Text(checksum + "  Shellmason-Setup-0.4.0.exe\n");

        return Bytes(body);
    }

    private static HttpResponseMessage Bytes(byte[] body) =>
        new(HttpStatusCode.OK) { Content = new ByteArrayContent(body) };

    private static string ReleaseJson(string version, bool draft = false, bool includeAsset = true, bool includeChecksum = true, int size = 12)
    {
        var checksum = includeChecksum
            ? """
              ,
                  {
                    "name": "Shellmason-Setup-VERSION.exe.sha256",
                    "browser_download_url": "https://github.com/T2112/Shellmason/releases/download/vVERSION/Shellmason-Setup-VERSION.exe.sha256",
                    "size": 80
                  }
              """
            : "";
        var asset = includeAsset
            ? """
              , "assets": [
                  {
                    "name": "Shellmason-Setup-VERSION.exe",
                    "browser_download_url": "https://github.com/T2112/Shellmason/releases/download/vVERSION/Shellmason-Setup-VERSION.exe",
                    "size": SIZE
                  }
              """ + checksum + "\n            ]"
            : ", \"assets\": []";
        return ("""
            {
              "tag_name": "vVERSION",
              "draft": DRAFT,
              "prerelease": false,
              "html_url": "https://github.com/T2112/Shellmason/releases/tag/vVERSION",
              "body": "Notes"
            """ + asset + "}")
            .Replace("VERSION", version, StringComparison.Ordinal)
            .Replace("DRAFT", draft ? "true" : "false", StringComparison.Ordinal)
            .Replace("SIZE", size.ToString(), StringComparison.Ordinal);
    }

    private static HttpResponseMessage JsonResponse(string json) => Text(json);

    private static HttpResponseMessage Text(string json) =>
        new(HttpStatusCode.OK) { Content = new StringContent(json) };

    private sealed class ScriptedHandler : HttpMessageHandler
    {
        private readonly Func<HttpRequestMessage, HttpResponseMessage> _respond;
        private readonly bool _stallChecksum;

        public ScriptedHandler(Func<HttpRequestMessage, HttpResponseMessage> respond, bool stallChecksum = false)
        {
            _respond = respond;
            _stallChecksum = stallChecksum;
        }

        public string? Authorization { get; private set; }

        public string UserAgent { get; private set; } = "";

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Authorization = request.Headers.Authorization?.ToString();
            UserAgent = request.Headers.UserAgent.ToString();
            if (_stallChecksum && request.RequestUri?.AbsoluteUri.EndsWith(".sha256", StringComparison.Ordinal) == true)
                await Task.Delay(Timeout.InfiniteTimeSpan, cancellationToken).ConfigureAwait(false);

            return _respond(request);
        }
    }

    private sealed class LogCapture : IDisposable
    {
        public LogCapture()
        {
            Path = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "shellmason-update-log-" + Guid.NewGuid().ToString("N") + ".log");
            UpdateLog.OverridePath.Value = Path;
        }

        public string Path { get; }

        public string Text => File.Exists(Path) ? File.ReadAllText(Path) : "";

        public void Dispose()
        {
            UpdateLog.OverridePath.Value = null;
            if (File.Exists(Path))
                File.Delete(Path);
        }
    }
}
