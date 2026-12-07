<#
.SYNOPSIS
  Makes the file you upload to Google Play (.aab):
  raises the version, runs the tests, builds a signed release bundle,
  and checks it is signed with your upload key (not the debug key).

.EXAMPLE
  .\scripts\release.ps1              # 1.0.0+1 -> 1.0.1+2 (bug-fix update)
  .\scripts\release.ps1 -Bump minor  # 1.0.1+2 -> 1.1.0+3 (new features)
  .\scripts\release.ps1 -Bump none   # rebuild without changing the version
#>
param(
    [ValidateSet('patch', 'minor', 'major', 'none')][string]$Bump = 'patch',
    [switch]$SkipTests
)

. "$PSScriptRoot\_common.ps1"
$flutter = Get-Flutter
Set-Location $ProjectRoot

# --- signing key must exist -------------------------------------------------
$keyProps = Join-Path $ProjectRoot 'android\key.properties'
if (-not (Test-Path $keyProps)) {
    Write-Host 'STOPPED: android\key.properties is missing. See store\LAUNCH.md step 2.' -ForegroundColor Red
    exit 1
}
$props = @{}
Get-Content $keyProps | Where-Object { $_ -match '=' } | ForEach-Object {
    $k, $v = $_ -split '=', 2
    $props[$k.Trim()] = $v.Trim()
}
if ($props.storePassword -eq 'YOUR_PASSWORD' -or -not (Test-Path $props.storeFile)) {
    Write-Host 'STOPPED: key.properties still has placeholders, or the .jks file is missing.' -ForegroundColor Red
    exit 1
}

# --- version ----------------------------------------------------------------
$pubspec = Join-Path $ProjectRoot 'pubspec.yaml'
$text = Get-Content $pubspec -Raw
if ($text -notmatch '(?m)^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)') {
    throw 'Could not read "version: x.y.z+n" from pubspec.yaml'
}
$maj = [int]$Matches[1]; $min = [int]$Matches[2]; $pat = [int]$Matches[3]; $build = [int]$Matches[4]
$old = "$maj.$min.$pat+$build"
switch ($Bump) {
    'major' { $maj++; $min = 0; $pat = 0; $build++ }
    'minor' { $min++; $pat = 0; $build++ }
    'patch' { $pat++; $build++ }
}
$new = "$maj.$min.$pat+$build"
if ($new -ne $old) {
    $text = $text -replace '(?m)^version:\s*\S+', "version: $new"
    [IO.File]::WriteAllText($pubspec, $text)
    Write-Ok "Version $old -> $new"
} else {
    Write-Warn "Version stays $old. Play rejects an upload whose build number (+$build) was used before."
}

# --- tests and build ----------------------------------------------------------
if (-not $SkipTests) {
    & "$PSScriptRoot\test.ps1"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
Invoke-Step 'Building signed release bundle' { & $flutter build appbundle --release }

# --- check the signature ---------------------------------------------------------
$aab = Join-Path $ProjectRoot 'build\app\outputs\bundle\release\app-release.aab'
$keytool = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'
if (Test-Path $keytool) {
    $fp = { param($s) [regex]::Match($s, 'SHA256:\s*([0-9A-F:]+)').Groups[1].Value }
    $bundleSig = & $fp ((& $keytool -printcert -jarfile $aab 2>&1) | Out-String)
    $keySig = & $fp ((& $keytool -list -v -keystore $props.storeFile -storepass $props.storePassword -alias $props.keyAlias 2>&1) | Out-String)
    if ($bundleSig -and $bundleSig -eq $keySig) {
        Write-Ok 'Signature check: signed with your upload key.'
    } else {
        Write-Host 'WARNING: the bundle is NOT signed with your upload key. Do not upload it.' -ForegroundColor Red
        exit 1
    }
}

$size = '{0:N1} MB' -f ((Get-Item $aab).Length / 1MB)
Write-Host ''
Write-Ok "Ready to upload ($size, version $new):"
Write-Host "  $aab"
Write-Host ''
Write-Host 'Next: upload it in Play Console, then save the version change with:'
Write-Host "  .\scripts\commit.ps1 `"Release $($new -replace '\+.*')`""
