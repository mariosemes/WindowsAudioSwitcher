# Working on Windows Audio Switcher

Short rules for anyone (person or agent) changing this repository. The README's Development section has the
details.

## Before you call a change done

- `dotnet build WindowsAudioSwitcher.sln` and `dotnet test WindowsAudioSwitcher.sln` (Windows, .NET 8 SDK), or push:
  Gitea's Tests workflow runs every test under Wine on the server (`ci/release.Dockerfile`, target `test`;
  `ci/testrunner` runs xunit in-process, as the stock runners crash on Wine).
- Dev builds and tests run with `WINDOWSAUDIOSWITCHER_DATA_DIR` pointing at a scratch folder, so they never touch
  the installed app's settings, lock or autostart entry.
- A bug fix comes with a test that fails without it.

## Releasing

- Gitea makes releases: Actions → Release → Run workflow (`.gitea/workflows/release.yml`; "Dry run" is on by
  default). It commits the csproj `<Version>`, builds, tests and makes the installer in `ci/release.Dockerfile`,
  and `ci/publish-release.mjs` publishes it on the public `msemes/WindowsAudioSwitcher-Releases` with the
  installer's SHA-256 in the notes, then tags the source. Releases need the owner's go.
- The in-app updater (0.8.0 and later) trusts only that repository's URLs on git.mariosem.es
  (`Updates/UpdateUrls.cs`). Copies before 0.8.0 still check GitHub (`mariosemes/WindowsAudioSwitcher`), which
  got 0.8.0 as the last release there so they move over; it is archived and gets nothing new.
- `build\release.ps1 -Local` still builds the installer on a PC; don't use it to publish.
