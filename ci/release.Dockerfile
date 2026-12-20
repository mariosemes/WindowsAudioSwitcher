# syntax=docker/dockerfile:1
# Windows Audio Switcher's release build on Linux, run by .gitea/workflows/release.yml:
#   publish  dotnet publish of the self-contained win-x64 app (EnableWindowsTargeting) and the
#            in-process test runner (ci/testrunner)
#   test     every xunit test, run with Windows .NET under Wine (the stock runners crash on Wine's
#            Console.OutputEncoding, so ci/testrunner runs them in-process)
#   installer  the Inno Setup installer, ISCC run under Wine
#   out      the installer alone, exported with `docker build --output type=local,...`
# Build context: the repository root. Inputs: --build-arg VERSION=x.y.z.
ARG VERSION=0.0.0

FROM mcr.microsoft.com/dotnet/sdk:8.0 AS publish
ARG VERSION
WORKDIR /src
COPY . .
RUN --mount=type=cache,target=/root/.nuget/packages \
    set -e; \
    four="$(echo "${VERSION%%-*}" | awk -F. '{printf "%d.%d.%d.0", $1, $2, $3}')"; \
    dotnet publish src/WindowsAudioSwitcher/WindowsAudioSwitcher.csproj -c Release -r win-x64 --self-contained true \
      /p:PublishProfile=Installer /p:EnableWindowsTargeting=true \
      /p:Version=${VERSION} /p:AssemblyVersion=${four} /p:FileVersion=${four} /p:InformationalVersion=${VERSION} \
      --nologo -v minimal; \
    test -f src/WindowsAudioSwitcher/bin/Release/net8.0-windows/win-x64/publish/WindowsAudioSwitcher.exe; \
    dotnet build ci/testrunner/TestRunner.csproj -c Release /p:EnableWindowsTargeting=true --nologo -v minimal

FROM debian:trixie AS wine
RUN dpkg --add-architecture i386 && apt-get update \
 && apt-get install -y --no-install-recommends wine wine64 wine32:i386 ca-certificates curl unzip xvfb xauth \
 && rm -rf /var/lib/apt/lists/*
ENV WINEDEBUG=-all WINEPREFIX=/wine DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
# Inno Setup 6 (as release.ps1 uses on the PC), installed silently into the prefix.
ARG INNO=6.7.4
RUN curl -fsSL --retry 3 -o /tmp/is.exe "https://github.com/jrsoftware/issrc/releases/download/is-$(echo ${INNO} | tr . _)/innosetup-${INNO}.exe" \
 && (xvfb-run -a wine /tmp/is.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /CURRENTUSER /DIR='C:\inno' || true) \
 && test -f /wine/drive_c/inno/ISCC.exe && rm /tmp/is.exe
# The Windows .NET 8 runtime for the tests (net8.0-windows, WPF), from the SDK zip.
ARG DOTNET=8.0.428
RUN curl -fsSL --retry 3 -o /tmp/sdk.zip "https://builds.dotnet.microsoft.com/dotnet/Sdk/${DOTNET}/dotnet-sdk-${DOTNET}-win-x64.zip" \
 && mkdir -p /wine/drive_c/dotnet && unzip -q /tmp/sdk.zip -d /wine/drive_c/dotnet && rm /tmp/sdk.zip

FROM wine AS test
COPY --from=publish /src /src
# The runner exits 1 when a test fails and 2 when none ran; either fails the build.
RUN set -e; cd /src; \
    timeout 600 wine 'C:\dotnet\dotnet.exe' 'Z:\src\ci\testrunner\bin\Release\net8.0-windows\TestRunner.dll' > /tmp/tests.txt 2>&1; rc=$?; \
    tr -d '\r' < /tmp/tests.txt | grep -vE '^[0-9a-f]{4}:(err|fixme|warn)' | grep -E '^(FAIL|SKIP|[0-9]+ passed)' -A2 || true; \
    exit $rc

FROM wine AS installer
ARG VERSION
COPY --from=publish /src /src
# The tests must have passed: this stage needs a file the test stage only makes on success.
COPY --from=test /src/ci/testrunner/TestRunner.csproj /tmp/tests-passed
RUN set -e; cd /src/installer; \
    wine 'C:\inno\ISCC.exe' /Q "/DAppVersion=${VERSION}" \
      '/DSourceDir=Z:\src\src\WindowsAudioSwitcher\bin\Release\net8.0-windows\win-x64\publish' \
      '/DOutputDir=Z:\out' 'Z:\src\installer\installer.iss'; \
    test -f "/out/WindowsAudioSwitcher-${VERSION}-setup.exe"; ls -la /out

FROM scratch AS out
COPY --from=installer /out/ /
