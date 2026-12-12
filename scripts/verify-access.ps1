# Checks the access model against the seeded org as the real demo users. Run after scripts/setup.ps1.
# Usage: powershell -File scripts/verify-access.ps1
$ErrorActionPreference = 'Continue'
$env:SF_SKIP_NEW_VERSION_CHECK = 'true'
$failed = 0

function Get-Count($user, $soql) {
    $r = & sf data query --query $soql --target-org $user --json 2>$null | Out-String | ConvertFrom-Json
    return [int]$r.result.totalSize
}
function Assert-Count($label, $user, $soql, $expected) {
    $actual = Get-Count $user $soql
    if ($actual -eq $expected) { Write-Host "ok   $label ($actual)" }
    else { Write-Host "FAIL $label (expected $expected, got $actual)"; $script:failed++ }
}

Assert-Count 'rep-a sees all 22 Line A opportunities (peers included)' 'rep-a' "SELECT COUNT() FROM Opportunity WHERE Product_Line__c = 'Line A'" 22
Assert-Count 'rep-a sees no Line B opportunity' 'rep-a' "SELECT COUNT() FROM Opportunity WHERE Product_Line__c = 'Line B'" 0
Assert-Count 'rep-b sees no Line A opportunity' 'rep-b' "SELECT COUNT() FROM Opportunity WHERE Product_Line__c = 'Line A'" 0
Assert-Count 'rep-b sees all 18 Line B opportunities' 'rep-b' "SELECT COUNT() FROM Opportunity WHERE Product_Line__c = 'Line B'" 18
Assert-Count 'mgr-a sees all 22 Line A opportunities' 'mgr-a' "SELECT COUNT() FROM Opportunity WHERE Product_Line__c = 'Line A'" 22
Assert-Count 'mgr-a sees no Line B opportunity' 'mgr-a' "SELECT COUNT() FROM Opportunity WHERE Product_Line__c = 'Line B'" 0
Assert-Count 'revops sees all 40 opportunities' 'revops' 'SELECT COUNT() FROM Opportunity' 40
Assert-Count 'rep-a sees no Account that has only Line B opportunities' 'rep-a' "SELECT COUNT() FROM Account WHERE AccountNumber IN ('SEED-21','SEED-22','SEED-23','SEED-24','SEED-25','SEED-26','SEED-27','SEED-28','SEED-29','SEED-30')" 0

if ($failed -gt 0) { Write-Host "$failed check(s) failed."; exit 1 }
Write-Host 'All access checks passed.'
