<#
    .SYNOPSIS
        Installs the three class-based DSC resource variants used by the
        credential diagnostics on a disposable CI worker.

    .PARAMETER ModulePath
        The module directory in which to install the test modules.

    .EXAMPLE
        ./tests/Integration/Install-CredentialProbe.ps1 -ModulePath 'C:/TestModules'
#>
[CmdletBinding()]
param
(
    [Parameter(Mandatory)]
    [string] $ModulePath
)

$ErrorActionPreference = 'Stop'
$source = Get-Content -LiteralPath "$PSScriptRoot/Fixtures/CredentialProbe/CredentialProbe.psm1" -Raw

foreach ($name in 'NullableCredentialProbe', 'RequiredCredentialProbe', 'OptionalCredentialProbe')
{
    $module = Join-Path -Path $ModulePath -ChildPath $name
    $null = New-Item -Path $module -ItemType Directory -Force
    $content = $source.Replace('CredentialProbe', $name)

    if ($name -ne 'NullableCredentialProbe')
    {
        $content = $content -replace '\[AllowNull\(\)\]', ''
    }

    if ($name -eq 'OptionalCredentialProbe')
    {
        $content = $content.Replace('[DscProperty(Mandatory)]', '[DscProperty()]')
    }

    Set-Content -LiteralPath "$module/$name.psm1" -Value $content -Encoding UTF8
    New-ModuleManifest -Path "$module/$name.psd1" -RootModule "$name.psm1" -ModuleVersion '1.0.0' -DscResourcesToExport $name
}
