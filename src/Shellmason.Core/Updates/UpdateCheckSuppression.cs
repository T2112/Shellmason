// Personal project by Thomas Schueler.
// Developed on personal time using personal equipment.
// Not related to any employment.

namespace Shellmason.Core.Updates;

public static class UpdateCheckSuppression
{
    public const string Argument = "--no-update-check";

    public const string EnvironmentVariable = "SHELLMASON_NO_UPDATE_CHECK";

    public static bool IsSuppressed(IEnumerable<string>? args, string? environmentValue)
    {
        if (IsTruthy(environmentValue))
            return true;

        if (args is null)
            return false;

        foreach (var arg in args)
        {
            if (string.Equals(arg, Argument, StringComparison.OrdinalIgnoreCase))
                return true;
        }

        return false;
    }

    public static bool IsTruthy(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
            return false;

        var trimmed = value.Trim();
        return trimmed.Equals("1", StringComparison.OrdinalIgnoreCase)
            || trimmed.Equals("true", StringComparison.OrdinalIgnoreCase)
            || trimmed.Equals("yes", StringComparison.OrdinalIgnoreCase);
    }
}
