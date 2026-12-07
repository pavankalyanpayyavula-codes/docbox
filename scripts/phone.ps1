<#
.SYNOPSIS
  Builds the app and puts it on your phone.
  - Phone connected with USB debugging: installs and opens it.
  - Phone connected for file transfer only: copies the APK to its
    Download folder; tap it there to install.

.EXAMPLE
  .\scripts\phone.ps1            # debug build (fast, test ads)
  .\scripts\phone.ps1 -Release   # release build (how users will get it)
#>
param([switch]$Release)

. "$PSScriptRoot\_common.ps1"
$flutter = Get-Flutter
Set-Location $ProjectRoot

$mode = if ($Release) { 'release' } else { 'debug' }
Invoke-Step "Building $mode APK" { & $flutter build apk "--$mode" }
$apk = Join-Path $ProjectRoot "build\app\outputs\flutter-apk\app-$mode.apk"

# 1) USB debugging available: install with adb.
$adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
if (Test-Path $adb) {
    $devices = & $adb devices | Select-Object -Skip 1 | Where-Object { $_ -match '\tdevice$' }
    if ($devices) {
        Invoke-Step 'Installing on phone (USB debugging)' { & $adb install -r $apk }
        & $adb shell monkey -p com.pavankalyan.docbox -c android.intent.category.LAUNCHER 1 | Out-Null
        Write-Ok 'Installed and opened DocBox on your phone.'
        exit 0
    }
}

# 2) File transfer only: copy the APK into the phone's Download folder.
$shell = New-Object -ComObject Shell.Application
$phone = $shell.NameSpace(17).Items() | Where-Object { $_.Type -match 'phone|device' -or $_.Name -match 'Pixel|Galaxy|Redmi|Phone' } | Select-Object -First 1
if (-not $phone) {
    Write-Host 'No phone found. Plug it in and choose "File transfer", or turn on USB debugging.' -ForegroundColor Red
    Write-Host "The APK is here: $apk"
    exit 1
}
$storage = $phone.GetFolder.Items() | Select-Object -First 1
$download = $storage.GetFolder.Items() | Where-Object { $_.Name -eq 'Download' } | Select-Object -First 1
if (-not $download) { throw "No Download folder on $($phone.Name)." }

$named = Join-Path (Split-Path $apk) "DocBox-$mode.apk"
Copy-Item $apk $named -Force
Write-Host "Copying to $($phone.Name) > Download (this can take a minute)..."
$download.GetFolder.CopyHere($named, 16)
for ($i = 0; $i -lt 90; $i++) {
    Start-Sleep -Seconds 2
    if ($download.GetFolder.Items() | Where-Object { $_.Name -like "DocBox-$mode*" }) { break }
}
Write-Ok "Copied DocBox-$mode.apk to $($phone.Name) > Download."
Write-Host 'On the phone: Files > Downloads > tap the file > Install (or Update).'
