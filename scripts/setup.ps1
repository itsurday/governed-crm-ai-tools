# Creates or reuses scratch org "gcai", deploys force-app, generates users, runs seed data.
# Usage: powershell -File scripts/setup.ps1 [-Alias gcai] [-DefinitionFile config/project-scratch-def.json] [-DurationDays 30]
param(
    [string]$Alias = 'gcai',
    [string]$DefinitionFile = 'config/project-scratch-def.json',
    [int]$DurationDays = 30
)
$ErrorActionPreference = 'Continue'  # sf writes warnings to stderr; failures are caught via exit codes
$env:SF_SKIP_NEW_VERSION_CHECK = 'true'
Set-Location (Split-Path -Parent $PSScriptRoot)
$org = $Alias

function Invoke-Sf {
    & sf @args
    if ($LASTEXITCODE -ne 0) { throw "sf $($args -join ' ') failed with exit code $LASTEXITCODE" }
}

# Reuse the org if it is listed, connected and not expired.
$reuse = $false
$json = & sf org list --json 2>$null | Out-String | ConvertFrom-Json
if ($json -and $json.result.scratchOrgs) {
    $existing = $json.result.scratchOrgs | Where-Object { $_.alias -eq $org -and -not $_.isExpired }
    if ($existing) { $reuse = $true }
}

if ($reuse) {
    Write-Host "Reusing scratch org '$org'."
} else {
    Write-Host "Creating scratch org '$org'."
    Invoke-Sf org create scratch --target-dev-hub dev-hub --definition-file $DefinitionFile --alias $org --duration-days $DurationDays --set-default --wait 15
}

$metadata = Get-ChildItem force-app -Recurse -File | Where-Object { $_.Name -ne '.gitkeep' }
if ($metadata) {
    Invoke-Sf project deploy start --target-org $org --source-dir force-app
} else {
    Write-Host 'force-app has no metadata yet, skipping deploy.'
}

& powershell -NoProfile -File (Join-Path $PSScriptRoot 'setup-users.ps1') -Alias $org
if ($LASTEXITCODE -ne 0) { throw 'setup-users.ps1 failed' }

if (Test-Path (Join-Path $PSScriptRoot 'seed.apex')) {
    Invoke-Sf apex run --target-org $org --file scripts/seed.apex
}
Write-Host 'Setup finished.'
