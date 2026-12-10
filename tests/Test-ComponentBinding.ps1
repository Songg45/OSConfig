#Requires -Version 5.1
# Run the installer against parameter-only stand-ins. No component body executes.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$fixture = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$scripts = Join-Path $fixture 'scripts'
$null = New-Item $scripts -ItemType Directory -Force
try {
    $installer = Get-Item (Join-Path $root 'Install-OSConfig.ps1')
    $source = [IO.File]::ReadAllText($installer.FullName)
    $ast = (Get-Command $installer.FullName).ScriptBlock.Ast
    $guard = $ast.Find({ param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
            $node.Name -eq 'Test-IsAdministrator'
    }, $false).Body.Extent
    $source = $source.Remove($guard.StartOffset, $guard.EndOffset - $guard.StartOffset)
    $entry = Join-Path $fixture $installer.Name
    [IO.File]::WriteAllText($entry, $source.Insert($guard.StartOffset, '{ return $true }'))

    $profilePath = 'C:\Users\Binding Test'
    foreach ($file in Get-ChildItem (Join-Path $root 'scripts') -Filter '*.ps1') {
        if ($file.Name -notlike 'Install-*.ps1' -and $file.Name -ne 'Seed-UserProfile.ps1') { continue }
        $block = (Get-Command $file.FullName).ScriptBlock.Ast.ParamBlock.Extent.Text
        $probe = @'

[pscustomobject]@{
    Bound = $PSBoundParameters
    FullName = $FullName
    CompanyName = $CompanyName
    SeedRoot = $SeedRoot
    UserProfileRoot = $UserProfileRoot
}
'@
        [IO.File]::WriteAllText((Join-Path $scripts $file.Name), $block + $probe)
        $component = $file.BaseName -replace '^Install-', ''
        if ($component -eq 'Seed-UserProfile') { $component = 'UserProfileSeed' }
        foreach ($force in $false, $true) {
            foreach ($skip in $false, $true) {
                $result = & $entry -Component $component -UserProfileRoot $profilePath -ForceDownload:$force -SkipValidation:$skip
                $forceName = if ($result.Bound.ContainsKey('Force')) { 'Force' } else { 'ForceDownload' }
                if ([bool]$result.Bound[$forceName] -ne $force -or [bool]$result.Bound['SkipValidation'] -ne $skip) {
                    throw "Switch binding failed for $component (force=$force, skip=$skip)"
                }
                if ($component -eq 'UserProfileSeed' -and
                    ($result.SeedRoot -ne $profilePath -or $result.FullName -ne 'Alex Morgan' -or
                     $result.CompanyName -ne 'Northwind Research' -or $result.Bound.ContainsKey('FullName'))) {
                    throw 'Profile seed lost the selected path or identity defaults.'
                }
                if ($component -eq 'EverydayApps' -and $result.UserProfileRoot -ne $profilePath) {
                    throw 'EverydayApps lost the selected profile path.'
                }
            }
        }
    }
    'Component binding checks passed.'
} finally {
    if ((Split-Path (Resolve-Path $fixture).Path) -eq [IO.Path]::GetTempPath().TrimEnd('\','/')) {
        Remove-Item -LiteralPath $fixture -Recurse -Force
    }
}
