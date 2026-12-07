<#
.SYNOPSIS
  Checks the code and runs all automatic tests.

.EXAMPLE
  .\scripts\test.ps1
  .\scripts\test.ps1 -Phone      # also runs the on-phone test (phone with USB debugging)
#>
param([switch]$Phone)

. "$PSScriptRoot\_common.ps1"
$flutter = Get-Flutter
Set-Location $ProjectRoot

Invoke-Step 'Getting packages' { & $flutter pub get | Out-Null }
Invoke-Step 'Checking code (flutter analyze)' { & $flutter analyze --no-fatal-infos }
Invoke-Step 'Running unit and widget tests' { & $flutter test }
if ($Phone) {
    Invoke-Step 'Running on-phone test' { & $flutter test integration_test }
}

Write-Host ''
Write-Ok 'All checks passed.'
