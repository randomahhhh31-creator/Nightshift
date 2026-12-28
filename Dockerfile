# syntax=docker/dockerfile:1.10
FROM mcr.microsoft.com/dotnet/sdk:8.0.419-bookworm-slim-amd64@sha256:3e7b0cefe1b00a350ffb0e06b4e1271a4e791df6b8ac4239be05f1ae2736fcff AS builder
# Godot loads Fontconfig even when importing assets headlessly.
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends libfontconfig1=2.14.1-4 \
    && rm -rf /var/lib/apt/lists/*
USER app
ENV HOME=/home/app DOTNET_ROOT=/usr/share/dotnet DOTNET_CLI_TELEMETRY_OPTOUT=1
WORKDIR /home/app

ADD --checksum=sha256:c7316e1fd782ad276a4d985a7673b5976eaaa8d90561a2bea5289210dc53e9ba --chmod=0444 https://github.com/godotengine/godot-builds/releases/download/4.5-stable/Godot_v4.5-stable_linux.x86_64.zip godot.zip
ADD --checksum=sha256:375d83b661794f91746d2dec9b569a99d4d24f85a70c4ec0068aafb18b551d53 --chmod=0444 https://github.com/godotengine/godot-builds/releases/download/4.5-stable/Godot_v4.5-stable_export_templates.tpz templates.tpz
ADD --checksum=sha256:8a7e348538e7eb91351696911689f49e3d4f63f8bab517432bbe159b8b1104a2 --chmod=0444 https://api.nuget.org/v3-flatcontainer/microsoft.netframework.referenceassemblies.net48/1.0.3/microsoft.netframework.referenceassemblies.net48.1.0.3.nupkg net48.zip
ADD --checksum=sha256:98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5 --chmod=0444 https://github.com/godotengine/webrtc-native/releases/download/1.2.2-stable/godot-extension-webrtc_native.zip webrtc.zip

RUN --network=none pwsh -NoProfile -Command - <<'PS'
$ErrorActionPreference = 'Stop'
[IO.Compression.ZipFile]::ExtractToDirectory("$HOME/godot.zip", "$HOME/bin")
[IO.Compression.ZipFile]::ExtractToDirectory("$HOME/net48.zip", "$HOME/refs")
$dest = "$HOME/.local/share/godot/export_templates/4.5.stable"
New-Item -ItemType Directory -Force $dest | Out-Null
$templates = [IO.Compression.ZipFile]::OpenRead("$HOME/templates.tpz")
$exe = 'windows_release_x86_64.exe'
[IO.Compression.ZipFileExtensions]::ExtractToFile($templates.GetEntry("templates/$exe"), "$dest/$exe")
$templates.Dispose()
PS

COPY --chown=app:app . ./src/
RUN --network=none set -eu; \
    godot="$HOME/bin/Godot_v4.5-stable_linux.x86_64"; \
    chmod +x "$godot"; \
    mkdir out; \
    pwsh -NoProfile -File src/p2p/Fetch.ps1 -Archive "$HOME/webrtc.zip" -WindowsOnly; \
    "$godot" --headless --path src --import; \
    "$godot" --headless --path src --export-release Windows "$HOME/out/Nightshift.exe"; \
    "$godot" --headless --path src/air --import; \
    "$godot" --headless --path src/air --export-release Windows "$HOME/out/NightshiftAir.exe" > air.log 2>&1 || { cat air.log; exit 1; }; \
    if grep -E "SCRIPT ERROR|SHADER ERROR|Failed to load" air.log; then exit 1; fi; \
    for game in Nightshift NightshiftAir; do grep -qa "webrtc_native.windows.template_release.x86_64.dll" "out/$game.exe"; done; \
    pwsh -NoProfile -File src/launcher/Build.ps1 -Output "$HOME/out" -ReferenceAssemblies "$HOME/refs/build/.NETFramework/v4.8"

FROM scratch
COPY --from=builder /home/app/out/*.exe /
