// Personal project by Thomas Schueler.
// Developed on personal time using personal equipment.
// Not related to any employment.

using Shellmason.Core.Updates;

namespace Shellmason.Tests;

public class UpdateCheckSuppressionTests
{
    [Fact]
    public void Flag_or_environment_suppresses_the_check()
    {
        Assert.True(UpdateCheckSuppression.IsSuppressed(new[] { "--no-update-check" }, null));
        Assert.True(UpdateCheckSuppression.IsSuppressed(new[] { "--NO-UPDATE-CHECK" }, null));
        Assert.True(UpdateCheckSuppression.IsSuppressed(Array.Empty<string>(), "1"));
        Assert.True(UpdateCheckSuppression.IsSuppressed(null, "true"));
        Assert.True(UpdateCheckSuppression.IsSuppressed(null, "YES"));
        Assert.False(UpdateCheckSuppression.IsSuppressed(new[] { "--tree", "command-tree.json" }, null));
        Assert.False(UpdateCheckSuppression.IsSuppressed(Array.Empty<string>(), "0"));
        Assert.False(UpdateCheckSuppression.IsSuppressed(null, ""));
        Assert.Equal("--no-update-check", UpdateCheckSuppression.Argument);
        Assert.Equal("SHELLMASON_NO_UPDATE_CHECK", UpdateCheckSuppression.EnvironmentVariable);
    }
}
