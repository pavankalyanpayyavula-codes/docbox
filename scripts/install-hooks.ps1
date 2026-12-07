<#
.SYNOPSIS
  Turns on the pre-commit check (.githooks/pre-commit) for this copy of the
  project. Run once after cloning.
#>
. "$PSScriptRoot\_common.ps1"
Set-Location $ProjectRoot
git config core.hooksPath .githooks
Write-Ok 'Pre-commit check is on: tests run before every commit.'
