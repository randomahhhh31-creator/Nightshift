param(
    [string]$Output = "$PSScriptRoot\..\build",
    [string]$ReferenceAssemblies
)
$ErrorActionPreference = "Stop"
$framework = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
New-Item -ItemType Directory -Path $Output -Force | Out-Null
$wpf = "WindowsBase", "PresentationCore", "PresentationFramework"
$common = "System.Xaml", "System.Net.Http", "System.Web.Extensions"
if ($ReferenceAssemblies) {
    # Cross-compile the same .NET Framework launcher using the SDK's Roslyn.
    $compiler = "dotnet"
    $options = @("$env:DOTNET_ROOT/sdk/$env:DOTNET_SDK_VERSION/Roslyn/bincore/csc.dll", "/noconfig", "/nostdlib+", "/deterministic+")
    $options += $wpf + $common + @("mscorlib", "System", "System.Core", "System.Xml") | ForEach-Object { "/reference:$ReferenceAssemblies/$_.dll" }
} else {
    $compiler = "$framework\csc.exe"
    $options = @($wpf | ForEach-Object { "/reference:$framework\WPF\$_.dll" })
    $options += $common | ForEach-Object { "/reference:$_.dll" }
}
$resources = "Window.xaml", "air.jpg", "cover.jpg" | ForEach-Object { "/resource:$(Join-Path $PSScriptRoot $_),$_" }
& $compiler @options /nologo /optimize+ /target:winexe /platform:x64 /codepage:65001 @resources `
    "/out:$(Join-Path $Output NightshiftLauncher.exe)" (Join-Path $PSScriptRoot Launcher.cs)
if ($LASTEXITCODE) { throw "Launcher build failed" }
