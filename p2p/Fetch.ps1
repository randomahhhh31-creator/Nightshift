# Installs the official Godot WebRTC extension into both games. Run once after cloning.
# The Docker build runs the same script on an archive it has already downloaded. It needs only
# the Windows library, as a file to pack, so nothing native from the archive runs there.
param([string]$Archive, [switch]$WindowsOnly)
$ErrorActionPreference = 'Stop'
$version = '1.2.2-stable'
$digest = '98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5'
$url = "https://github.com/godotengine/webrtc-native/releases/download/$version/godot-extension-webrtc_native.zip"
$root = Split-Path $PSScriptRoot -Parent
$temp = $null
if (-not $Archive) {
    $temp = Join-Path ([IO.Path]::GetTempPath()) ("nightshift-webrtc-" + [Guid]::NewGuid().ToString('N') + '.zip')
    $Archive = $temp
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -Uri $url -OutFile $Archive -UseBasicParsing
}
try {
    if ((Get-FileHash $Archive -Algorithm SHA256).Hash -ne $digest) { throw "WebRTC archive does not match the pinned SHA-256." }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    # Only the platforms these projects build, run or test on.
    $wanted = '^addons/webrtc_native/(LICENSE\.[^/]+|webrtc_native\.gdextension|lib/libwebrtc_native\.(windows|linux|android)\.template_(debug|release)\.(x86_64|arm64)\.(dll|so))$'
    if ($WindowsOnly) { $wanted = '^addons/webrtc_native/(LICENSE\.[^/]+|lib/libwebrtc_native\.windows\.template_release\.x86_64\.dll)$' }
    $zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $Archive).Path)
    try {
        foreach ($entry in $zip.Entries) {
            if ($entry.FullName -notmatch $wanted -or $entry.FullName -match '(windows|linux)\..*arm64') { continue }
            foreach ($project in $root, (Join-Path $root 'air')) {
                $target = Join-Path $project $entry.FullName
                New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
            }
        }
    } finally { $zip.Dispose() }
    Write-Output "webrtc-native $version installed in both projects."
} finally { if ($temp) { Remove-Item $temp -ErrorAction SilentlyContinue } }
