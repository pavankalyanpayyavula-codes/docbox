<#
.SYNOPSIS
  Runs the tests, then commits every change and pushes it to GitHub.
  Stops if a test fails or a signing secret is about to be committed.

.EXAMPLE
  .\scripts\commit.ps1 "Add dark mode to the PDF viewer"
  .\scripts\commit.ps1 "Fix typo" -NoPush
#>
param(
    [Parameter(Mandatory = $true, Position = 0)][string]$Message,
    [switch]$NoPush
)

. "$PSScriptRoot\_common.ps1"
Set-Location $ProjectRoot

if (-not (git status --porcelain)) {
    Write-Ok 'Nothing to commit: no changes.'
    exit 0
}

# The pre-commit hook (if installed) runs the tests during "git commit".
$hooks = git config --get core.hooksPath
if ($hooks -ne '.githooks') {
    & "$PSScriptRoot\test.ps1"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Invoke-Step 'Staging changes' { git add -A }

$secrets = Test-StagedSecrets
if ($secrets) {
    git reset -q
    Write-Host "STOPPED: these files must never be committed: $($secrets -join ', ')" -ForegroundColor Red
    exit 1
}

Write-Host ''
git status --short
Invoke-Step 'Committing' { git commit -m $Message }

if ($NoPush) {
    Write-Warn 'Committed locally. Push later with: git push'
    exit 0
}
Invoke-Step 'Pushing to GitHub' { git push }

$url = (git remote get-url origin) -replace '\.git$', ''
Write-Host ''
Write-Ok "Done. Commit is on GitHub: $url/commits/main"
