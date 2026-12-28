# Run before pushing a feed to main. Launchers up to 1.3.0 show an error on a platform whose
# file is missing from a feed, so every feed must always hold both. -Download also verifies
# the public files. Exits 1 on any problem. Changes nothing.
param([string]$Folder=$PSScriptRoot,[switch]$Download)
$ErrorActionPreference='Stop'
$bad=@()
foreach ($c in 'racing','air','launcher') {
 $name=@{racing='Nightshift';air='NightshiftAir';launcher='NightshiftLauncher'}[$c]
 $d=Get-Content -Raw -LiteralPath (Join-Path $Folder "$c.json") | ConvertFrom-Json
 if ($d.version -notmatch '^\d{1,6}\.\d{1,6}\.\d{1,6}$') {$bad+="${c}: bad version"}
 if ($d.tag_name -ne "$c-v$($d.version)" -and $d.tag_name -ne 'v1.8.0') {$bad+="${c}: tag does not match the version"}
 foreach ($ext in 'exe','apk') {
  $a=@($d.assets | Where-Object name -eq "$name.$ext")
  if ($a.Count -ne 1) {$bad+="${c}: needs exactly one $name.$ext";continue}
  $a=$a[0]
  if ($a.browser_download_url -ne "https://github.com/randomahhhh31-creator/Nightshift/releases/download/$($d.tag_name)/$name.$ext") {$bad+="${c}: wrong URL for $name.$ext"}
  if ($a.digest -notmatch '^sha256:[0-9a-f]{64}$' -or $a.size -lt 1) {$bad+="${c}: bad size or digest for $name.$ext"}
  elseif ($Download) {
   $t=[IO.Path]::GetTempFileName()
   try {
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
    $ProgressPreference='SilentlyContinue'
    Invoke-WebRequest -Uri $a.browser_download_url -OutFile $t -UseBasicParsing
    if ((Get-Item $t).Length -ne $a.size -or "sha256:$((Get-FileHash $t -Algorithm SHA256).Hash.ToLowerInvariant())" -ne $a.digest) {$bad+="${c}: public $name.$ext does not match"}
   } catch {$bad+="${c}: cannot download $name.$ext"} finally {Remove-Item $t}
  }
 }
}
if ($bad) {$bad | ForEach-Object {Write-Output "FAIL $_"};exit 1}
Write-Output 'Feeds are complete.'
