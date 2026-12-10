#Requires -Version 5.1
# Exercise the production function against an in-memory account.
$ErrorActionPreference = 'Stop'
$seed = Join-Path (Split-Path $PSScriptRoot) 'scripts\Seed-UserProfile.ps1'
$ast = (Get-Command $seed).ScriptBlock.Ast
$function = $ast.Find({ param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Set-LocalUserFullName'
}, $false)
. ([scriptblock]::Create($function.Extent.Text))

$accountRecord = [pscustomobject]@{ Name = 'Demo'; SID = 'test-sid'; FullName = '' }
$count = @{ Draws = 0; Writes = 0 }
function Test-IsAdministrator { $true }
function Get-SeedProfileRecord { [pscustomobject]@{ PSChildName = $accountRecord.SID } }
function Get-LocalUser { param($SID) if ($SID -ne $accountRecord.SID) { throw 'Wrong lookup SID' }; $accountRecord }
function Set-LocalUser {
    param($SID, $FullName)
    if ($SID -ne $accountRecord.SID) { throw 'Wrong update SID' }
    $count.Writes++
    $accountRecord.FullName = $FullName
}
function Get-Random {
    param($InputObject)
    if ($InputObject.Count -lt 2) { throw 'Expected multiple candidate names' }
    $count.Draws++
    $InputObject[1]
}
foreach ($initial in '', '-SeedRoot', '-ForceDownload', '-SkipValidation') {
    $accountRecord.FullName = $initial
    $count.Draws = $count.Writes = 0
    Set-LocalUserFullName
    Set-LocalUserFullName
    if ($accountRecord.FullName -ne 'Robin Ellis' -or $count.Draws -ne 1 -or $count.Writes -ne 1) {
        throw "Selection or rerun failed for initial value '$initial'."
    }
}
Set-LocalUserFullName -RequestedName 'Operator Choice'
Set-LocalUserFullName
if ($accountRecord.FullName -ne 'Operator Choice' -or $count.Draws -ne 1 -or $count.Writes -ne 2) {
    throw 'Explicit override or subsequent preservation failed.'
}
$SkipFullName = $true
Set-LocalUserFullName -RequestedName 'Ignored'
if ($count.Writes -ne 2) { throw 'SkipFullName changed the account.' }
'Account display name checks passed.'
