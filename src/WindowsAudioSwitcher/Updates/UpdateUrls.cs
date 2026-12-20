namespace WindowsAudioSwitcher.Updates;

/// <summary>
/// Where updates come from: the public release repository on Gitea, and the allow-list for URLs
/// that arrive in its API response. A release-page URL is handed to ShellExecute and an installer
/// URL is downloaded and run, so both must point at that repository on git.mariosem.es over HTTPS.
/// The SHA-256 check covers integrity of the bytes; this covers where we send the user.
/// (Until 0.8.0 releases were on GitHub; those URLs are no longer trusted.)
/// </summary>
internal static class UpdateUrls
{
    public const string Host = "git.mariosem.es";
    public const string Owner = "msemes";
    public const string Repository = "WindowsAudioSwitcher-Releases";

    /// <summary>Gitea's "latest release" endpoint: drafts and pre-releases are never returned.</summary>
    public const string LatestReleaseApi = "https://" + Host + "/api/v1/repos/" + Owner + "/" + Repository + "/releases/latest";

    private const string RepoPathPrefix = "/" + Owner + "/" + Repository + "/";

    /// <summary>e.g. https://git.mariosem.es/msemes/WindowsAudioSwitcher-Releases/releases/tag/v0.8.0</summary>
    public static bool IsTrustedReleasePage(string? url) => IsRepoUrl(url, "releases");

    /// <summary>e.g. https://git.mariosem.es/msemes/WindowsAudioSwitcher-Releases/releases/download/v0.8.0/name-setup.exe</summary>
    public static bool IsTrustedDownload(string? url) => IsRepoUrl(url, "releases/download/");

    private static bool IsRepoUrl(string? url, string sub)
    {
        if (string.IsNullOrWhiteSpace(url) || !Uri.TryCreate(url, UriKind.Absolute, out var uri)) return false;
        // Uri normalises "/../" segments in AbsolutePath, so a traversal out of
        // the repo prefix fails the StartsWith check below. The trailing "/" of the
        // prefix keeps a longer repository name (".../WindowsAudioSwitcher-Releases2/")
        // from passing for this one.
        return uri.Scheme == Uri.UriSchemeHttps
            && string.Equals(uri.Host, Host, StringComparison.OrdinalIgnoreCase)
            && uri.IsDefaultPort
            && string.IsNullOrEmpty(uri.UserInfo)
            && uri.AbsolutePath.StartsWith(RepoPathPrefix + sub, StringComparison.OrdinalIgnoreCase);
    }
}
