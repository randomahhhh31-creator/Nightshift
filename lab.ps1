param([Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Tag,[switch]$Android)
$ErrorActionPreference="Stop"
Set-Location "$PSScriptRoot"
$dest="$PWD\build\$Tag"
if(Test-Path $dest){throw "Choose an unused tag"}
New-Item -ItemType Directory $dest|Out-Null
$env:APPDATA="$PWD\build\profile"
$env:JAVA_HOME="C:\Program Files\Microsoft\jdk-25.0.4.101-hotspot"
$env:ANDROID_HOME="D:\godotgptshi\.winbuild\sdk"
$exe="D:\Godot_v4.5-stable_win64.exe\Godot_v4.5-stable_win64_console.exe"
New-Item -ItemType Directory -Force "$env:APPDATA\Godot"|Out-Null
@('[gd_resource type="EditorSettings" format=3]','[resource]','export/android/java_sdk_path = "C:/Program Files/Microsoft/jdk-25.0.4.101-hotspot"','export/android/android_sdk_path = "D:/godotgptshi/.winbuild/sdk"')|Set-Content "$env:APPDATA\Godot\editor_settings-4.5.tres" -Encoding utf8NoBOM
git rev-parse HEAD |Set-Content "$dest\commit.txt"

& $exe --headless --path . --log-file "$dest\win.log" --export-release Windows "$dest\NightshiftNet.exe" *> "$dest\win.txt"
if($LASTEXITCODE -or !(Test-Path "$dest\NightshiftNet.exe")){throw "Windows export failed"}
if($Android){
 & $exe --headless --path . --log-file "$dest\apk.log" --export-release Android "$dest\unsigned.apk" *> "$dest\apk.txt"
 if($LASTEXITCODE -or !(Test-Path "$dest\unsigned.apk")){throw "APK export failed"}
 $bt="$env:ANDROID_HOME\build-tools\35.0.0"
 & "$bt\zipalign.exe" -P 16 4 "$dest\unsigned.apk" "$dest\aligned.apk"
 if($LASTEXITCODE){throw "Alignment failed"}
 $key="$PWD\build\lab-debug.keystore"
 if(!(Test-Path $key)){
 & "$env:JAVA_HOME\bin\keytool.exe" -genkeypair -keystore $key -storepass android -keypass android -alias androiddebugkey -dname "CN=Android Debug,O=Android,C=US" -keyalg RSA -keysize 2048 -validity 3650
 }
 & "$bt\apksigner.bat" sign --ks $key --ks-pass pass:android --out "$dest\NightshiftNet.apk" "$dest\aligned.apk"
 if($LASTEXITCODE){throw "Signing failed"}
 & "$bt\apksigner.bat" verify "$dest\NightshiftNet.apk"
 if($LASTEXITCODE){throw "Signature failed"}
 & "$bt\aapt.exe" dump badging "$dest\NightshiftNet.apk" |Select-String 'package:|sdkVersion|native-code'
}
Get-ChildItem $dest -Filter "NightshiftNet.*" |Select-Object Name,Length
