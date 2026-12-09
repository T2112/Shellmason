// Personal project by Thomas Schueler.
// Developed on personal time using personal equipment.
// Not related to any employment.

using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Principal;
using Microsoft.Win32.SafeHandles;

namespace PsGuiBuilder.Core.Updates;

public sealed class VerifiedInstaller : IDisposable
{
    private readonly FileStream _stream;
    private readonly long _size;
    private readonly string _sha256;

    internal VerifiedInstaller(string path, FileStream stream, long size, string sha256)
    {
        Path = path;
        _stream = stream;
        _size = size;
        _sha256 = sha256;
    }

    public string Path { get; }

    public void Reconfirm()
    {
        try
        {
            UpdateChecksum.Verify(_stream, _size, _sha256);
        }
        catch
        {
            var path = Path;
            Dispose();
            try
            {
                if (File.Exists(path))
                    File.Delete(path);
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                UpdateLog.Write("Could not delete the unverified download " + path + ": " + ex.Message);
            }

            throw;
        }
    }

    public void Dispose() => _stream.Dispose();
}

public static class UpdateDownloadLocation
{
    public static string Create()
    {
        var folder = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "Shellmason-update-" + Guid.NewGuid().ToString("N"));
        if (!TryCreateRestricted(folder))
            Directory.CreateDirectory(folder);

        return folder;
    }

    internal static bool BlocksInheritedAccess(string folder)
    {
        if (!OperatingSystem.IsWindows())
            return false;

        var security = new DirectoryInfo(folder).GetAccessControl();
        return security.AreAccessRulesProtected;
    }

    private static bool TryCreateRestricted(string folder)
    {
        if (!OperatingSystem.IsWindows())
            return false;

        try
        {
            var user = WindowsIdentity.GetCurrent().User;
            if (user is null)
                return false;

            var security = new DirectorySecurity();
            security.SetAccessRuleProtection(isProtected: true, preserveInheritance: false);
            security.AddAccessRule(new FileSystemAccessRule(
                user,
                FileSystemRights.FullControl,
                InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit,
                PropagationFlags.None,
                AccessControlType.Allow));
            new DirectoryInfo(folder).Create(security);
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or PlatformNotSupportedException or InvalidOperationException)
        {
            UpdateLog.Write("Could not restrict the update folder: " + ex.Message);
            return false;
        }
    }
}

internal static class UpdateFileLock
{
    private const uint GenericRead = 0x80000000;
    private const uint FileShareRead = 0x00000001;
    private const uint FileShareWrite = 0x00000002;
    private const uint FileAttributeNormal = 0x00000080;

    // Tests set this to exercise the path fallback without a non-local temp directory.
    internal static int? SimulatedReopenError { get; set; }

    internal static Action<string>? BeforePathOpen { get; set; }

    public static FileStream HoldForLaunch(FileStream writer)
    {
        if (writer is null)
            throw new ArgumentNullException(nameof(writer));

        var path = writer.Name;
        if (OperatingSystem.IsWindows() && SimulatedReopenError is null)
        {
            try
            {
                return ReopenReadOnly(writer);
            }
            catch (ReopenFailedException ex)
            {
                LogReopenFailure(ex.Error);
                writer.Dispose();
                return OpenPathReadOnly(path);
            }
        }

        if (SimulatedReopenError is int simulated)
            LogReopenFailure(simulated);

        writer.Dispose();
        return OpenPathReadOnly(path);
    }

    private static void LogReopenFailure(int error) =>
        UpdateLog.Write("ReOpenFile failed with Win32 error " + error + ". Opening the installer by path read-only instead.");

    private static FileStream OpenPathReadOnly(string path)
    {
        BeforePathOpen?.Invoke(path);
        try
        {
            return new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            throw UpdateLog.Block("Could not open the installer read-only after verification. " + ex.Message, ex);
        }
    }

    private static FileStream ReopenReadOnly(FileStream writer)
    {
        // The new handle's share mode has to allow the writer's access, so the first reopen
        // still shares write. After the writer is closed, a second reopen drops that share.
        SafeFileHandle bridge;
        try
        {
            bridge = Reopen(writer.SafeFileHandle, GenericRead, FileShareRead | FileShareWrite);
        }
        catch
        {
            writer.Dispose();
            throw;
        }

        writer.Dispose();
        try
        {
            var locked = Reopen(bridge, GenericRead, FileShareRead);
            return new FileStream(locked, FileAccess.Read, 4096);
        }
        finally
        {
            bridge.Dispose();
        }
    }

    private static SafeFileHandle Reopen(SafeFileHandle original, uint access, uint share)
    {
        var handle = ReOpenFile(original, access, share, 0);
        if (!handle.IsInvalid)
            return handle;

        var error = Marshal.GetLastWin32Error();
        handle.Dispose();
        if (error == 87)
        {
            handle = ReOpenFile(original, access, share, FileAttributeNormal);
            if (!handle.IsInvalid)
                return handle;

            error = Marshal.GetLastWin32Error();
            handle.Dispose();
        }

        throw new ReopenFailedException(error);
    }

    private sealed class ReopenFailedException : Exception
    {
        public ReopenFailedException(int error) => Error = error;

        public int Error { get; }
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern SafeFileHandle ReOpenFile(SafeFileHandle original, uint desiredAccess, uint shareMode, uint flags);
}
