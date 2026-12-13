# Generates the four demo users in a scratch org (default "gcai"). Usage: setup-users.ps1 [-Alias gcai]. Skips users whose alias already exists.
param([string]$Alias = 'gcai')
$ErrorActionPreference = 'Continue'  # sf writes warnings to stderr; failures are caught via exit codes
$env:SF_SKIP_NEW_VERSION_CHECK = 'true'
Set-Location (Split-Path -Parent $PSScriptRoot)
$org = $Alias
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

# Roles and permission assignments. Runs as Apex so one call covers every user and a re-run changes nothing.
# Wait until the permission set group is calculated (assignment needs status Updated).
for ($i = 0; $i -lt 24; $i++) {
    $g = & sf data query --target-org $org --query "SELECT Status FROM PermissionSetGroup WHERE DeveloperName = 'Sales_Rep_AI'" --json 2>$null | Out-String | ConvertFrom-Json
    if ($g.result.records.Count -eq 1 -and $g.result.records[0].Status -eq 'Updated') { break }
    Start-Sleep -Seconds 5
}

$list = & sf org list users --target-org $org --json 2>$null | Out-String | ConvertFrom-Json
$names = @{}
foreach ($u in $list.result) { if ($u.alias) { $names[$u.alias] = $u.username } }
$admin = (& sf org display --target-org $org --json 2>$null | Out-String | ConvertFrom-Json).result.username
$names['admin'] = $admin

$plan = @(
    @{ alias = 'admin';  role = 'VP_Sales';        sets = @();                                groups = @() },
    @{ alias = 'rep-a';  role = 'Line_A_Rep';      sets = @();                                groups = @('Sales_Rep_AI') },
    @{ alias = 'rep-b';  role = 'Line_B_Rep';      sets = @();                                groups = @('Sales_Rep_AI') },
    @{ alias = 'mgr-a';  role = 'Line_A_Manager';  sets = @('Sales_Manager', 'AI_Tools_User'); groups = @() },
    @{ alias = 'revops'; role = 'Revenue_Ops';     sets = @('Revenue_Ops');                   groups = @() }
)
$apex = New-Object System.Text.StringBuilder
[void]$apex.AppendLine("List<PermissionSetAssignment> add = new List<PermissionSetAssignment>();")
foreach ($p in $plan) {
    $uname = $names[$p.alias]
    if (-not $uname) { throw "No username known for alias '$($p.alias)'" }
    $sets = ($p.sets | ForEach-Object { "'$_'" }) -join ','
    $groups = ($p.groups | ForEach-Object { "'$_'" }) -join ','
    [void]$apex.AppendLine("{ User u = [SELECT Id, UserRoleId FROM User WHERE Username = '$uname'];")
    [void]$apex.AppendLine("  Id roleId = [SELECT Id FROM UserRole WHERE DeveloperName = '$($p.role)'].Id;")
    [void]$apex.AppendLine("  if (u.UserRoleId != roleId) { u.UserRoleId = roleId; update u; }")
    [void]$apex.AppendLine("  Set<Id> have = new Set<Id>(); for (PermissionSetAssignment a : [SELECT PermissionSetId, PermissionSetGroupId FROM PermissionSetAssignment WHERE AssigneeId = :u.Id]) { have.add(a.PermissionSetId); }")
    [void]$apex.AppendLine("  for (PermissionSet ps : [SELECT Id FROM PermissionSet WHERE Name IN ($(if ($sets) { $sets } else { "''" }))]) { if (!have.contains(ps.Id)) add.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id)); }")
    [void]$apex.AppendLine("  for (PermissionSetGroup g : [SELECT Id FROM PermissionSetGroup WHERE DeveloperName IN ($(if ($groups) { $groups } else { "''" }))]) { Boolean found = false; for (PermissionSetAssignment a : [SELECT Id FROM PermissionSetAssignment WHERE AssigneeId = :u.Id AND PermissionSetGroupId = :g.Id]) { found = true; } if (!found) add.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetGroupId = g.Id)); } }")
}
[void]$apex.AppendLine("insert add;")
Write-Host 'Setting roles and permission assignments.'
$apex.ToString() | & sf apex run --target-org $org | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Role and permission assignment failed with exit code $LASTEXITCODE" }
