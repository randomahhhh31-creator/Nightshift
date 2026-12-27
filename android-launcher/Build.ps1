param([string]$Sdk=$env:ANDROID_HOME,[string]$Jdk=$env:JAVA_HOME,[string]$Output="$PSScriptRoot\..\build\android-launcher")
$ErrorActionPreference='Stop'
$env:JAVA_HOME=$Jdk
$bt="$Sdk\build-tools\35.0.0"
$android="$Sdk\platforms\android-35\android.jar"
function Invoke-BuildStep([string]$exe,[string[]]$arguments) {
    & $exe @arguments
    if($LASTEXITCODE){ throw "Build failed in $exe" }
}
New-Item -ItemType Directory -Force "$Output\classes","$Output\assets" | Out-Null
Copy-Item "$PSScriptRoot\..\launcher\cover.jpg" "$Output\assets\cover.jpg" -Force
Copy-Item "$PSScriptRoot\..\launcher\air.jpg" "$Output\assets\air.jpg" -Force
Invoke-BuildStep "$bt\aapt2.exe" @("compile","--dir","$PSScriptRoot\res","-o","$Output\res.zip")
Invoke-BuildStep "$bt\aapt2.exe" @("link","-o","$Output\base.apk","-I",$android,"--manifest","$PSScriptRoot\AndroidManifest.xml","-A","$Output\assets","$Output\res.zip")
Invoke-BuildStep "$Jdk\bin\javac.exe" @("-encoding","UTF-8","-source","8","-target","8","-classpath",$android,"-d","$Output\classes","$PSScriptRoot\src\InstallerFile.java","$PSScriptRoot\src\Main.java")
Invoke-BuildStep "$Jdk\bin\jar.exe" @("cf","$Output\classes.jar","-C","$Output\classes",".")
Invoke-BuildStep "$bt\d8.bat" @("--release","--min-api","24","--lib",$android,"--output",$Output,"$Output\classes.jar")
Invoke-BuildStep "$Jdk\bin\jar.exe" @("uf","$Output\base.apk","-C",$Output,"classes.dex")
Invoke-BuildStep "$bt\zipalign.exe" @("-f","4","$Output\base.apk","$Output\unsigned.apk")
