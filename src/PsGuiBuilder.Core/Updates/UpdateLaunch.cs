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

    public static FileStream HoldForLaunch(FileStream writer)
    {
        if (writer is null)
            throw new ArgumentNullException(nameof(writer));

        if (!OperatingSystem.IsWindows())
        {
            var path = writer.Name;
            writer.Dispose();
            return new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
        }

        // Reopen the same file object. A path lookup here could observe a swapped file.
        var handle = ReOpenFile(writer.SafeFileHandle, GenericRead, FileShareRead, 0);
        if (handle.IsInvalid)
        {
            var error = Marshal.GetLastWin32Error();
            handle.Dispose();
            writer.Dispose();
            throw UpdateLog.Block("Could not keep the installer open after verification (Windows error " + error + ").");
        }

        var reader = new FileStream(handle, FileAccess.Read, 4096);
        writer.Dispose();
        return reader;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern SafeFileHandle ReOpenFile(SafeFileHandle original, uint desiredAccess, uint shareMode, uint flags);
}
