# Shared helpers for the DocBox scripts. Not run directly.

# Native tools (flutter, git) write normal progress to stderr; in Windows
# PowerShell 5.1 'Stop' would treat that as a failure. Exit codes are checked instead.
$ErrorActionPreference = 'Continue'
$ProjectRoot = Split-Path -Parent $PSScriptRoot

function Get-Flutter {
    $cmd = Get-Command flutter -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    if (Test-Path 'D:\flutter\bin\flutter.bat') { return 'D:\flutter\bin\flutter.bat' }
    throw 'Flutter not found. Install it or add its bin folder to PATH.'
}

function Invoke-Step([string]$Title, [scriptblock]$Action) {
    Write-Host ''
    Write-Host "==> $Title" -ForegroundColor Cyan
    & $Action
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAILED: $Title" -ForegroundColor Red
        exit $LASTEXITCODE
    }
}

function Write-Ok([string]$Text) { Write-Host $Text -ForegroundColor Green }
function Write-Warn([string]$Text) { Write-Host $Text -ForegroundColor Yellow }

# Files that must never be committed.
$SecretPatterns = @('key.properties', '*.jks', '*.keystore', 'local.properties')

function Test-StagedSecrets {
    $staged = git -C $ProjectRoot diff --cached --name-only
    $bad = @()
    foreach ($f in $staged) {
        $leaf = Split-Path $f -Leaf
        foreach ($p in $SecretPatterns) { if ($leaf -like $p) { $bad += $f } }
    }
    return $bad
}
