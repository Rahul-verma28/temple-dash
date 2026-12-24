# Builds the signed Play Store bundle (build/release/TempleDash.aab) and a signed release APK.
#
# First run: creates your upload key at D:\Rahul\keys\templedash-upload.jks. You choose the
# password; it is never written into the project. BACK UP the .jks file and the password:
# without them you can never publish an update to the same Play listing.
#
# Run from the project folder:   powershell -ExecutionPolicy Bypass -File tools\make_release.ps1

$ErrorActionPreference = "Stop"
$godot   = "D:\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe"
$keytool = "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"
$keyDir  = "D:\Rahul\keys"
$key     = Join-Path $keyDir "templedash-upload.jks"
$alias   = "upload"
$project = Split-Path -Parent $PSScriptRoot

if (-not (Test-Path $key)) {
    New-Item -ItemType Directory -Force $keyDir | Out-Null
    Write-Host "Creating your upload key. keytool will ask for a password and your name; remember the password."
    & $keytool -genkeypair -v -keystore $key -alias $alias -keyalg RSA -keysize 2048 -validity 10000
    if ($LASTEXITCODE -ne 0) { throw "keytool failed" }
}

$secure = Read-Host "Upload key password" -AsSecureString
$plain  = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))

# Godot reads the release keystore from these variables, so nothing is saved in export_presets.cfg.
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $key
$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $alias
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $plain
try {
    New-Item -ItemType Directory -Force (Join-Path $project "build\release") | Out-Null
    & $godot --headless --path $project --export-release "Android Release AAB" "build/release/TempleDash.aab"
    & $godot --headless --path $project --export-release "Android Release APK" "build/release/TempleDash-release.apk"
} finally {
    Remove-Item Env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD -ErrorAction SilentlyContinue
    $plain = $null
}
Get-ChildItem (Join-Path $project "build\release") | Format-Table Name, @{n="MB";e={[math]::Round($_.Length/1MB,1)}}
Write-Host "Upload build/release/TempleDash.aab in the Play Console. Raise version/code in export_presets.cfg for every new upload."
