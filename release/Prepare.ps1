# Run only on final binaries after Android signing and verification. No publishing.
param(
 [Parameter(Mandatory)][ValidateSet('racing','air','launcher')]$Component,
 [Parameter(Mandatory)][ValidatePattern('^\d{1,6}\.\d{1,6}\.\d{1,6}$')]$Version,
 [Parameter(Mandatory)][string]$Directory,
 [switch]$Bridge
)
$ErrorActionPreference='Stop'
$name=@{racing='Nightshift';air='NightshiftAir';launcher='NightshiftLauncher'}[$Component]
$tag="$Component-v$Version"
if ($Bridge) {
 $expected=if ($Component -eq 'launcher') {'1.3.0'} else {'1.8.0'}
 if ($Version -ne $expected) {throw 'Wrong bridge version'}
 $tag='v1.8.0'
}
$assets=foreach ($ext in 'exe','apk') {
 $f=Get-Item -LiteralPath (Join-Path $Directory "$name.$ext")
 if ($f.Length -lt 1 -or $f.Length -gt 800000000) {throw 'Invalid asset size'}
 [ordered]@{name=$f.Name;size=$f.Length;digest="sha256:$((Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant())"
 browser_download_url="https://github.com/randomahhhh31-creator/Nightshift/releases/download/$tag/$($f.Name)"}
}
$data=[ordered]@{version=$Version;tag_name=$tag;changelog="release/$Component.md";assets=$assets}
[IO.File]::WriteAllText((Join-Path $PSScriptRoot "$Component.json"),($data|ConvertTo-Json -Depth 4)+[Environment]::NewLine)
