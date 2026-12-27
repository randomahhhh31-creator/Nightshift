param([string]$Output = "$PSScriptRoot\..\build")
$ErrorActionPreference = "Stop"
$framework = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
New-Item -ItemType Directory -Path $Output -Force | Out-Null
$refs = @("WindowsBase", "PresentationCore", "PresentationFramework") | ForEach-Object { "/reference:$framework\WPF\$_.dll" }
& "$framework\csc.exe" /nologo /optimize+ /target:winexe /platform:x64 /codepage:65001 @refs /reference:System.Xaml.dll /reference:System.Net.Http.dll /reference:System.Web.Extensions.dll "/resource:$PSScriptRoot\Window.xaml,Window.xaml" "/resource:$PSScriptRoot\air.jpg,air.jpg" "/resource:$PSScriptRoot\cover.jpg,cover.jpg" "/out:$Output\NightshiftLauncher.exe" "$PSScriptRoot\Launcher.cs"
if ($LASTEXITCODE) { throw "Launcher build failed" }
