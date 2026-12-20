# syntax=docker/dockerfile:1
# Spike: does Windows Audio Switcher (.NET 8 WPF) build, test and package on Linux?
FROM mcr.microsoft.com/dotnet/sdk:8.0 AS publish
WORKDIR /src
COPY . .
RUN --mount=type=cache,target=/root/.nuget/packages \
    dotnet publish src/WindowsAudioSwitcher/WindowsAudioSwitcher.csproj -c Release -r win-x64 --self-contained true \
      /p:PublishProfile=Installer /p:EnableWindowsTargeting=true /p:Version=0.7.2 --nologo -v minimal \
 && ls -la src/WindowsAudioSwitcher/bin/Release/net8.0-windows/win-x64/publish/ \
 && dotnet build ci/testrunner/TestRunner.csproj -c Release /p:EnableWindowsTargeting=true --nologo -v minimal \
 && ls ci/testrunner/bin/Release/net8.0-windows/ | head -40

FROM debian:trixie AS wine
RUN dpkg --add-architecture i386 && apt-get update \
 && apt-get install -y --no-install-recommends wine wine64 wine32:i386 ca-certificates curl unzip xvfb xauth \
 && rm -rf /var/lib/apt/lists/*
ENV WINEDEBUG=-all WINEPREFIX=/wine
# Inno Setup 6, installed silently into the prefix.
ARG INNO=6.7.4
RUN curl -fsSL --retry 3 -o /tmp/is.exe "https://github.com/jrsoftware/issrc/releases/download/is-$(echo ${INNO} | tr . _)/innosetup-${INNO}.exe" \
 && (xvfb-run -a wine /tmp/is.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /CURRENTUSER /DIR='C:\inno' || true) \
 && ls /wine/drive_c/inno/ISCC.exe && rm /tmp/is.exe
# The Windows .NET 8 SDK, for `dotnet test` of a net8.0-windows test project (WPF), unzipped.
ARG DOTNET=8.0.428
RUN curl -fsSL -o /tmp/sdk.zip "https://builds.dotnet.microsoft.com/dotnet/Sdk/${DOTNET}/dotnet-sdk-${DOTNET}-win-x64.zip" \
 && mkdir -p /wine/drive_c/dotnet && unzip -q /tmp/sdk.zip -d /wine/drive_c/dotnet && rm /tmp/sdk.zip

FROM wine AS installer
COPY --from=publish /src /src
RUN cd /src/installer && wine 'C:\inno\ISCC.exe' /DAppVersion=0.7.2 '/DSourceDir=Z:\src\src\WindowsAudioSwitcher\bin\Release\net8.0-windows\win-x64\publish' '/DOutputDir=Z:\out' 'Z:\src\installer\installer.iss' 2>&1 | tail -5 && ls -la /out

FROM wine AS test
COPY --from=publish /src /src
RUN cd /src && DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 timeout 900 wine 'C:\dotnet\dotnet.exe' test 'Z:\src\tests\WindowsAudioSwitcher.Tests\WindowsAudioSwitcher.Tests.csproj' -c Release --no-build 2>&1 | tail -30
