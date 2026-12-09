// Personal project by Thomas Schueler.
// Developed on personal time using personal equipment.
// Not related to any employment.

using System.Diagnostics;
using System.Text;
using PsGuiBuilder.Core.Execution;
using PsGuiBuilder.Tests.Support;

namespace PsGuiBuilder.Tests;

public class ProcessScriptInvokerTests
{
    [Fact]
    public async Task Captures_stdout_stderr_and_exit_code()
    {
        var (invoker, script) = CreateShell(
            unix: "printf 'hello\\n'; printf 'bad\\n' >&2; exit 3\n",
            windows: "[Console]::Out.WriteLine('hello'); [Console]::Error.WriteLine('bad'); exit 3");

        var output = new CollectingOutput();
        var code = await invoker.InvokeAsync(ScriptRequest.Plain(script), output, CancellationToken.None);

        Assert.Equal(3, code);
        Assert.Contains("hello", output.Stdout, StringComparison.Ordinal);
        Assert.Contains("bad", output.Stderr, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Cancel_stops_a_long_running_script()
    {
        var (invoker, script) = CreateShell(
            unix: "sleep 30\n",
            windows: "Start-Sleep -Seconds 30");

        using var cts = new CancellationTokenSource();
        var started = Stopwatch.StartNew();
        var running = invoker.InvokeAsync(ScriptRequest.Plain(script), new CollectingOutput(), cts.Token);
        await Task.Delay(400);
        cts.Cancel();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => running);
        Assert.True(started.Elapsed < TimeSpan.FromSeconds(15), $"Cancellation took {started.Elapsed}.");
    }

    [Fact]
    public void Temp_script_path_uses_the_shellmason_prefix()
    {
        var path = ProcessScriptInvoker.CreateTempScriptPath();
        var name = Path.GetFileName(path);
        Assert.StartsWith("Shellmason-", name, StringComparison.Ordinal);
        Assert.EndsWith(".ps1", name, StringComparison.OrdinalIgnoreCase);
        var id = name["Shellmason-".Length..^".ps1".Length];
        Assert.Equal(32, id.Length);
        Assert.True(id.All(static c => c is >= '0' and <= '9' or >= 'a' and <= 'f'));
        Assert.StartsWith(Path.GetTempPath(), path, StringComparison.Ordinal);
        Assert.DoesNotContain("PsGuiBuilder", name, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public async Task A_long_script_is_named_shellmason_and_deleted_afterwards()
    {
        var (shell, script, cleanup) = await CreateEncodedShellAsync();
        try
        {
            var output = new CollectingOutput();
            var code = await new ProcessScriptInvoker(shell).InvokeAsync(ScriptRequest.Plain(script), output, CancellationToken.None);

            Assert.Equal(0, code);
            var recorded = output.Stdout
                .Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries)
                .Select(line => line.Trim())
                .First(line => line.Contains("Shellmason-", StringComparison.Ordinal));
            Assert.EndsWith(".ps1", recorded, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("PsGuiBuilder", recorded, StringComparison.OrdinalIgnoreCase);
            Assert.False(File.Exists(recorded));
        }
        finally
        {
            cleanup();
        }
    }

    private static (ProcessScriptInvoker Invoker, string Script) CreateShell(string unix, string windows)
    {
        if (File.Exists("/bin/sh"))
        {
            var shell = new PowerShellShell("/bin/sh", "-s", new UTF8Encoding(encoderShouldEmitUTF8Identifier: false), ScriptDelivery.StandardInput);
            return (new ProcessScriptInvoker(shell), unix);
        }

        var powershell = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe");
        if (File.Exists(powershell))
            return (new ProcessScriptInvoker(PowerShellShell.ForExecutable(powershell)), windows);

        Assert.Fail("No shell was available to exercise process execution.");
        throw new InvalidOperationException();
    }

    private static async Task<(PowerShellShell Shell, string Script, Action Cleanup)> CreateEncodedShellAsync()
    {
        if (!OperatingSystem.IsWindows())
        {
            if (!File.Exists("/bin/sh"))
            {
                Assert.Fail("No shell was available to exercise a long script file.");
                throw new InvalidOperationException();
            }

            var directory = Path.Combine(Path.GetTempPath(), "shellmason-stub-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(directory);
            var stub = Path.Combine(directory, "stub.sh");
            await File.WriteAllTextAsync(stub, "#!/bin/sh\nprintf '%s\\n' \"$@\"\nexit 0\n");
            File.SetUnixFileMode(
                stub,
                UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
            var shell = new PowerShellShell(
                stub,
                "",
                new UTF8Encoding(encoderShouldEmitUTF8Identifier: false),
                ScriptDelivery.EncodedCommand);
            return (shell, new string('x', 12_000), () => Directory.Delete(directory, recursive: true));
        }

        var powershell = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe");
        if (File.Exists(powershell))
        {
            var script = "Write-Output $PSCommandPath" + Environment.NewLine + "#" + new string('x', 12_000);
            return (PowerShellShell.ForExecutable(powershell), script, static () => { });
        }

        Assert.Fail("No shell was available to exercise a long script file.");
        throw new InvalidOperationException();
    }
}
