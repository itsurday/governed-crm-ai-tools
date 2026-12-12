# Generates the four demo users in scratch org "gcai". Skips users whose alias already exists.
$ErrorActionPreference = 'Continue'  # sf writes warnings to stderr; failures are caught via exit codes
$env:SF_SKIP_NEW_VERSION_CHECK = 'true'
Set-Location (Split-Path -Parent $PSScriptRoot)
$org = 'gcai'
$users = 'rep-a', 'rep-b', 'mgr-a', 'revops'

# Users that already exist in this org (alias list is per org, so a recreated org starts empty).
$json = & sf org list users --target-org $org --json 2>$null | Out-String | ConvertFrom-Json
$known = @()
if ($json) { $known = @($json.result | ForEach-Object { $_.alias }) }

foreach ($u in $users) {
    if ($known -contains $u) { Write-Host "User '$u' exists, skipping."; continue }
    Write-Host "Generating user '$u'."
    & sf org create user --definition-file "config/users/$u.json" --set-alias $u --target-org $org --set-unique-username
    if ($LASTEXITCODE -ne 0) { throw "Generating user '$u' failed with exit code $LASTEXITCODE" }
}
