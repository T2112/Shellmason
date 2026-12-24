// Personal project by Thomas Schueler.
// Developed on personal time using personal equipment.
// Not related to any employment.

using System.Diagnostics;
using System.Globalization;
using System.Net;
using System.Security.Cryptography;
using System.Text.Json;
using Shellmason.Core.CommandTree;

namespace Shellmason.Core.Updates;

public static class UpdateChecksum
{
    public static string Parse(string text)
    {
        var line = "";
        foreach (var candidate in text.Split('\n', '\r'))
        {
            if (candidate.Trim().Length > 0)
            {
                line = candidate.Trim();
                break;
            }
        }

        if (line.StartsWith("sha256:", StringComparison.OrdinalIgnoreCase))
            line = line["sha256:".Length..].Trim();

        var token = line.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? "";
        var digest = token.ToLowerInvariant();
        if (digest.Length != 64 || digest.Any(character => !Uri.IsHexDigit(character)))
            throw new UpdateCheckException("The published checksum is not a SHA-256 hex digest.");

        return digest;
    }

    public static string File(string path)
    {
        using var stream = System.IO.File.OpenRead(path);
        var hash = SHA256.HashData(stream);
        return Convert.ToHexString(hash).ToLowerInvariant();
    }

    public static void Verify(string path, long expectedSize, string expectedSha256)
    {
        using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
        Verify(stream, expectedSize, expectedSha256);
    }

    public static void Verify(Stream stream, long expectedSize, string expectedSha256)
    {
        if (stream is null)
            throw new ArgumentNullException(nameof(stream));
        if (!stream.CanSeek)
            throw new UpdateCheckException("The download could not be rechecked.");

        if (stream.Length != expectedSize)
        {
            var message = "Download is " + stream.Length + " bytes, but the release says " + expectedSize + ".";
            UpdateLog.Write("Update blocked because it could not be verified: " + message);
            throw new UpdateCheckException(message);
        }

        if (string.IsNullOrWhiteSpace(expectedSha256))
            throw UpdateLog.Block("The release checksum is missing.");

        stream.Position = 0;
        var actual = Convert.ToHexString(SHA256.HashData(stream)).ToLowerInvariant();
        if (!actual.Equals(expectedSha256, StringComparison.OrdinalIgnoreCase))
        {
            throw UpdateLog.Block(
                "The download checksum does not match the release. The release published "
                + expectedSha256.Trim()
                + " and the download is "
                + actual
                + ".");
        }
    }
}

public static class UpdateLog
{
    internal static readonly AsyncLocal<string?> OverridePath = new();

    public const string FileName = "update.log";

    public static string PathFor(string applicationData) =>
        Path.Combine(applicationData, CommandTreeLocations.UserFolderName, FileName);

    public static UpdateVerificationException Block(string reason, Exception? inner = null)
    {
        VerificationBlocked(reason);
        return new UpdateVerificationException(reason, inner);
    }

    public static void VerificationBlocked(string reason) =>
        Write("Update blocked because it could not be verified: " + reason);

    public static void Write(string message)
    {
        var line = DateTimeOffset.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture) + " " + message;
        Trace.TraceError(line);
        try
        {
            var path = OverridePath.Value;
            if (string.IsNullOrWhiteSpace(path))
            {
                var root = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
                if (string.IsNullOrWhiteSpace(root))
                    return;

                path = PathFor(root);
            }

            var directory = Path.GetDirectoryName(path);
            if (!string.IsNullOrEmpty(directory))
                Directory.CreateDirectory(directory);

            System.IO.File.AppendAllText(path, line + Environment.NewLine);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
        }
    }
}

public static class UpdateSkipStore
{
    public static string PathFor(string applicationData) =>
        Path.Combine(applicationData, CommandTreeLocations.UserFolderName, "skipped-update.json");

    public static string? Load(string path)
    {
        if (string.IsNullOrWhiteSpace(path) || !System.IO.File.Exists(path))
            return null;

        try
        {
            using var document = JsonDocument.Parse(System.IO.File.ReadAllText(path));
            if (!document.RootElement.TryGetProperty("skippedVersion", out var property) || property.ValueKind != JsonValueKind.String)
                return null;

            var value = property.GetString()?.Trim();
            return string.IsNullOrEmpty(value) ? null : value;
        }
        catch (Exception ex) when (ex is JsonException or IOException)
        {
            return null;
        }
    }

    public static void Save(string path, string version)
    {
        if (string.IsNullOrWhiteSpace(path))
            throw new ArgumentException("A skip file path is required.", nameof(path));

        var directory = Path.GetDirectoryName(path);
        if (!string.IsNullOrEmpty(directory))
            Directory.CreateDirectory(directory);

        var json = JsonSerializer.Serialize(new { skippedVersion = UpdateVersion.PublishedText(version) });
        System.IO.File.WriteAllText(path, json);
    }
}

public static class UpdateInstaller
{
    public const string AbortedArgument = "--update-aborted";

    public const string SetupLogName = "setup.log";

    public static readonly string[] SilentFlags =
    {
        "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/CLOSEAPPLICATIONS"
    };

    public static string LogFile(string? applicationData, string tempDirectory)
    {
        if (!string.IsNullOrWhiteSpace(applicationData))
            return Path.Combine(applicationData, CommandTreeLocations.UserFolderName, SetupLogName);

        if (string.IsNullOrWhiteSpace(tempDirectory))
            throw new ArgumentException("A temp directory is required when AppData is missing.", nameof(tempDirectory));

        return Path.Combine(tempDirectory, "Shellmason-" + SetupLogName);
    }

    public static string PrepareLogFile(string? applicationData, string tempDirectory)
    {
        var preferred = LogFile(applicationData, tempDirectory);
        if (TryCreateParent(preferred))
            return preferred;

        var fallback = Path.Combine(
            string.IsNullOrWhiteSpace(tempDirectory) ? Path.GetTempPath() : tempDirectory,
            "Shellmason-" + SetupLogName);
        TryCreateParent(fallback);
        return fallback;
    }

    public static IReadOnlyList<string> Arguments(string logFile)
    {
        if (string.IsNullOrWhiteSpace(logFile))
            throw new ArgumentException("A setup log path is required.", nameof(logFile));

        var args = new string[SilentFlags.Length + 2];
        SilentFlags.CopyTo(args, 0);
        args[^2] = LogSwitch(logFile);
        args[^1] = "/RELAUNCH";
        return args;
    }

    public static string LogSwitch(string logFile)
    {
        var quoted = logFile.IndexOfAny(new[] { ' ', '"' }) >= 0
            ? "\"" + logFile.Replace("\"", "", StringComparison.Ordinal) + "\""
            : logFile;
        return "/LOG=" + quoted;
    }

    private static bool TryCreateParent(string path)
    {
        try
        {
            var directory = Path.GetDirectoryName(path);
            if (!string.IsNullOrEmpty(directory))
                Directory.CreateDirectory(directory);
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return false;
        }
    }
}

public static class UpdateAbortNotice
{
    public static bool TryGetLogPath(IReadOnlyList<string> args, out string? logPath)
    {
        logPath = null;
        if (args is null)
            return false;

        for (var index = 0; index < args.Count; index++)
        {
            if (!string.Equals(args[index], UpdateInstaller.AbortedArgument, StringComparison.OrdinalIgnoreCase))
                continue;

            if (index + 1 < args.Count && !string.IsNullOrWhiteSpace(args[index + 1]))
                logPath = args[index + 1];
            return true;
        }

        return false;
    }

    public static string Notice(string? logText)
    {
        return "The update did not finish, so this copy was opened again. " + Reason(logText);
    }

    public static string Reason(string? logText)
    {
        if (string.IsNullOrWhiteSpace(logText))
            return "The setup log was empty. The installed files were left as they are.";

        var lines = logText
            .Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries)
            .Select(line => line.Trim())
            .Where(line => line.Length > 0)
            .ToArray();
        for (var index = lines.Length - 1; index >= 0; index--)
        {
            var line = lines[index];
            if (line.Contains("did not change the installed files", StringComparison.OrdinalIgnoreCase)
                || line.Contains("installed files are left", StringComparison.OrdinalIgnoreCase)
                || line.Contains("installed copy may not run", StringComparison.OrdinalIgnoreCase)
                || line.Contains("still running", StringComparison.OrdinalIgnoreCase))
                return line;
        }

        return "Setup stopped before it finished. The installed files were left as they are.";
    }

    public static string? ReadLog(string? logPath)
    {
        if (string.IsNullOrWhiteSpace(logPath) || !File.Exists(logPath))
            return null;

        try
        {
            using var stream = new FileStream(logPath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
            using var reader = new StreamReader(stream);
            return reader.ReadToEnd();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return null;
        }
    }
}

public sealed class GitHubUpdateClient : IDisposable
{
    private readonly HttpClient _http;
    private readonly HttpMessageHandler _handler;
    private readonly bool _disposeHandler;
    private readonly TimeSpan _checksumTimeout;

    public GitHubUpdateClient(HttpMessageHandler handler, string currentVersion, bool disposeHandler = false, TimeSpan? checksumTimeout = null)
    {
        if (handler is null)
            throw new ArgumentNullException(nameof(handler));

        _handler = handler;
        _disposeHandler = disposeHandler;
        _checksumTimeout = checksumTimeout ?? TimeSpan.FromSeconds(30);
        _http = new HttpClient(handler, disposeHandler: false)
        {
            Timeout = Timeout.InfiniteTimeSpan
        };
        foreach (var header in UpdateRelease.Headers(currentVersion))
            _http.DefaultRequestHeaders.TryAddWithoutValidation(header.Key, header.Value);
    }

    public static GitHubUpdateClient Create(string currentVersion)
    {
        var handler = new HttpClientHandler { AllowAutoRedirect = false };
        return new GitHubUpdateClient(handler, currentVersion, disposeHandler: true);
    }

    public async Task<UpdateStatus> CheckAsync(
        string current,
        string? skipped,
        bool installed,
        CancellationToken cancellationToken,
        string? url = null)
    {
        try
        {
            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
            timeout.CancelAfter(TimeSpan.FromSeconds(20));
            using var response = await SendAsync(new Uri(url ?? UpdateRelease.LatestReleaseUrl), HttpCompletionOption.ResponseContentRead, timeout.Token)
                .ConfigureAwait(false);
            var body = await response.Content.ReadAsStringAsync(timeout.Token).ConfigureAwait(false);
            if (response.StatusCode == HttpStatusCode.NotFound)
                return UpdateRelease.ErrorStatus(current, "No GitHub release has been published yet.");
            if (IsRateLimited(response.StatusCode, body))
                return UpdateRelease.ErrorStatus(current, "GitHub rate limit reached. Try again in a little while.");
            if (response.StatusCode != HttpStatusCode.OK)
                return UpdateRelease.ErrorStatus(current, "GitHub returned HTTP " + (int)response.StatusCode + " while checking for updates.");

            return UpdateRelease.Parse(body, current, skipped, installed);
        }
        catch (UpdateCheckException ex)
        {
            return UpdateRelease.ErrorStatus(current, ex.Message);
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or OperationCanceledException)
        {
            if (cancellationToken.IsCancellationRequested)
                throw;

            return UpdateRelease.ErrorStatus(current, "Could not reach GitHub to check for updates.");
        }
    }

    public async Task<VerifiedInstaller> DownloadAsync(
        UpdateStatus status,
        string destinationPath,
        Action<long, long>? progress,
        CancellationToken cancellationToken)
    {
        if (status.AssetUrl is null || status.AssetName is null || status.AssetSize is null)
            throw new UpdateCheckException("This release has no installer to download.");
        if (!UpdateUrls.IsGitHub(status.AssetUrl))
            throw new UpdateCheckException("The download URL is not a GitHub release URL.");

        FileStream? writer = null;
        FileStream? held = null;
        try
        {
            var checksumUrl = status.ChecksumUrl;
            if (string.IsNullOrWhiteSpace(checksumUrl) || !UpdateUrls.IsGitHub(checksumUrl))
                throw UpdateLog.Block("The release checksum is missing.");

            var directory = Path.GetDirectoryName(destinationPath);
            if (!string.IsNullOrEmpty(directory))
                Directory.CreateDirectory(directory);

            // Share.Read blocks a replacement while this handle is open. Launch uses the same file.
            writer = new FileStream(destinationPath, FileMode.Create, FileAccess.ReadWrite, FileShare.Read);
            await DownloadToStreamAsync(status.AssetUrl, writer, progress, cancellationToken).ConfigureAwait(false);
            await writer.FlushAsync(cancellationToken).ConfigureAwait(false);
            var checksum = await ReadChecksumAsync(checksumUrl, cancellationToken).ConfigureAwait(false);
            UpdateChecksum.Verify(writer, status.AssetSize.Value, checksum);
            held = UpdateFileLock.HoldForLaunch(writer);
            writer = null;
            var verified = new VerifiedInstaller(destinationPath, held, status.AssetSize.Value, checksum);
            try
            {
                verified.Reconfirm();
            }
            catch
            {
                verified.Dispose();
                held = null;
                throw;
            }

            held = null;
            return verified;
        }
        catch
        {
            writer?.Dispose();
            held?.Dispose();
            DeletePartial(destinationPath);
            throw;
        }
    }

    private async Task<string> ReadChecksumAsync(string url, CancellationToken cancellationToken)
    {
        string text;
        try
        {
            text = await DownloadTextAsync(url, cancellationToken).ConfigureAwait(false);
        }
        catch (Exception ex) when (IsChecksumFetchFailure(ex, cancellationToken))
        {
            throw UpdateLog.Block("The release checksum could not be fetched. " + ex.Message, ex);
        }

        try
        {
            return UpdateChecksum.Parse(text);
        }
        catch (UpdateCheckException ex) when (ex is not UpdateVerificationException)
        {
            throw UpdateLog.Block("The release checksum could not be parsed. " + ex.Message, ex);
        }
    }

    private static bool IsChecksumFetchFailure(Exception exception, CancellationToken cancellationToken)
    {
        if (exception is UpdateVerificationException)
            return false;

        if (cancellationToken.IsCancellationRequested && exception is OperationCanceledException)
            return false;

        return exception is HttpRequestException or TaskCanceledException or OperationCanceledException or UpdateCheckException;
    }

    private static void DeletePartial(string partial)
    {
        try
        {
            if (System.IO.File.Exists(partial))
                System.IO.File.Delete(partial);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            UpdateLog.Write("Could not delete the unverified download " + partial + ": " + ex.Message);
        }
    }

    public void Dispose()
    {
        _http.Dispose();
        if (_disposeHandler)
            _handler.Dispose();
    }

    private async Task DownloadToStreamAsync(string url, Stream output, Action<long, long>? progress, CancellationToken cancellationToken)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(TimeSpan.FromMinutes(10));
        using var response = await SendAsync(new Uri(url), HttpCompletionOption.ResponseHeadersRead, timeout.Token).ConfigureAwait(false);
        if (response.StatusCode != HttpStatusCode.OK)
        {
            var body = await response.Content.ReadAsStringAsync(timeout.Token).ConfigureAwait(false);
            if (IsRateLimited(response.StatusCode, body))
                throw new UpdateCheckException("GitHub rate limit reached. Try again in a little while.");

            throw new UpdateCheckException("GitHub returned HTTP " + (int)response.StatusCode + " while downloading the installer.");
        }

        var total = response.Content.Headers.ContentLength ?? 0;
        await using var input = await response.Content.ReadAsStreamAsync(timeout.Token).ConfigureAwait(false);
        var buffer = new byte[64 * 1024];
        long done = 0;
        while (true)
        {
            var read = await input.ReadAsync(buffer, timeout.Token).ConfigureAwait(false);
            if (read == 0)
                break;

            await output.WriteAsync(buffer.AsMemory(0, read), timeout.Token).ConfigureAwait(false);
            done += read;
            progress?.Invoke(done, total);
        }
    }

    private async Task<string> DownloadTextAsync(string url, CancellationToken cancellationToken)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(_checksumTimeout);
        using var response = await SendAsync(new Uri(url), HttpCompletionOption.ResponseContentRead, timeout.Token).ConfigureAwait(false);
        if (response.StatusCode != HttpStatusCode.OK)
        {
            var body = await response.Content.ReadAsStringAsync(timeout.Token).ConfigureAwait(false);
            if (IsRateLimited(response.StatusCode, body))
                throw new UpdateCheckException("Could not download the release checksum. GitHub rate limit reached.");

            throw new UpdateCheckException("Could not download the release checksum (HTTP " + (int)response.StatusCode + ").");
        }

        return await response.Content.ReadAsStringAsync(timeout.Token).ConfigureAwait(false);
    }

    private async Task<HttpResponseMessage> SendAsync(Uri uri, HttpCompletionOption option, CancellationToken cancellationToken)
    {
        for (var hop = 0; hop < 5; hop++)
        {
            if (!UpdateUrls.IsGitHub(uri.AbsoluteUri))
                throw new UpdateCheckException("The download URL is not a GitHub release URL.");

            using var request = new HttpRequestMessage(HttpMethod.Get, uri);
            var response = await _http.SendAsync(request, option, cancellationToken).ConfigureAwait(false);
            var code = (int)response.StatusCode;
            if (code is not (301 or 302 or 303 or 307 or 308))
                return response;

            var next = response.Headers.Location;
            response.Dispose();
            if (next is null)
                throw new UpdateCheckException("GitHub redirected without a location.");

            uri = next.IsAbsoluteUri ? next : new Uri(uri, next);
        }

        throw new UpdateCheckException("Too many redirects while contacting GitHub.");
    }

    private static bool IsRateLimited(HttpStatusCode status, string body)
    {
        if (status == HttpStatusCode.TooManyRequests)
            return true;

        if (status != HttpStatusCode.Forbidden)
            return false;

        var text = body.ToLowerInvariant();
        return text.Contains("rate limit", StringComparison.Ordinal) || text.Contains("secondary rate", StringComparison.Ordinal);
    }
}
