# Runs every test in the project and checks Apex coverage on the key classes.
# Usage: powershell -File scripts/test-all.ps1 [-TargetOrg gcai]
param([string]$TargetOrg = 'gcai')
$ErrorActionPreference = 'Continue'
$env:SF_SKIP_NEW_VERSION_CHECK = 'true'
Set-Location (Split-Path -Parent $PSScriptRoot)
$failed = @()
$tmp = Join-Path (Get-Location) 'test-results'   # git-ignored

function Invoke-Step([string]$name, [scriptblock]$body) {
    Write-Host "=== $name"
    & $body
    if ($LASTEXITCODE -ne 0) { Write-Host "FAILED: $name"; $script:failed += $name }
}

# 1. Apex: all local tests, with coverage, JSON result.
New-Item -ItemType Directory -Force $tmp | Out-Null
$resultFile = Join-Path $tmp 'apex-result.json'
Write-Host '=== Apex RunLocalTests'
& sf apex run test --target-org $TargetOrg --test-level RunLocalTests --code-coverage --result-format json --wait 30 --output-dir $tmp 2>$null | Out-File -Encoding utf8 $resultFile
if ($LASTEXITCODE -ne 0) { Write-Host 'FAILED: Apex tests'; $failed += 'Apex tests' }

$required = 'AiToolGateway','AiAudit','AiTool_SearchAccounts','AiTool_ListRenewalsDue','AiTool_GetOpportunitySummary','AiTool_ProposeOpportunityUpdate','AiTool_ProposeRenewal','AiProposalService'
try {
    $json = (Get-Content $resultFile -Raw) | ConvertFrom-Json
    $cov = @{}
    foreach ($c in $json.result.coverage.coverage) { $cov[$c.name] = $c }
    foreach ($name in $required) {
        $c = $cov[$name]
        if (-not $c) { Write-Host "FAILED: no coverage data for $name"; $failed += "coverage $name"; continue }
        $pct = [double]($c.totalCovered / [math]::Max(1, $c.totalLines) * 100)
        $line = '{0,-36} {1,6:N1}%' -f $name, $pct
        if ($pct -lt 90) { Write-Host "FAILED (<90%): $line"; $failed += "coverage $name" } else { Write-Host "ok: $line" }
    }
} catch {
    Write-Host "FAILED: cannot read Apex result: $_"; $failed += 'Apex result parse'
}

# 2. LWC unit tests and lint, 3. MCP server tests.
Invoke-Step 'npm run test:unit' { npm run test:unit }
Invoke-Step 'npm run lint' { npm run lint }
Push-Location mcp-server
Invoke-Step 'mcp-server npm test' { npm test }
Pop-Location

if ($failed.Count -gt 0) { Write-Host "TEST-ALL FAILED: $($failed -join '; ')"; exit 1 }
Write-Host 'TEST-ALL PASSED'
exit 0
