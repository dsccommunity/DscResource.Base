<#
    .SYNOPSIS
        Runs the DSC v3 PowerShell adapter credential diagnostics.

    .PARAMETER DscPath
        The path to the DSC v3 executable.

    .EXAMPLE
        ./tests/Integration/Invoke-CredentialProbeDscV3.ps1 -DscPath 'C:/dsc/dsc.exe'
#>
[CmdletBinding()]
param
(
    [Parameter(Mandatory)]
    [string] $DscPath
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$workingDirectory = Join-Path $env:AGENT_TEMPDIRECTORY ('dsc-credential-' + [guid]::NewGuid().ToString('N'))
$modulePath = Join-Path -Path $workingDirectory -ChildPath 'Modules'
& "$PSScriptRoot/Install-CredentialProbe.ps1" -ModulePath $modulePath
$env:PSModulePath = $modulePath + [System.IO.Path]::PathSeparator + $env:PSModulePath

$version = & $DscPath --version
if ($LASTEXITCODE -ne 0 -or $version -notmatch 'dsc 3\.')
{
    throw 'The diagnostic requires a working Microsoft DSC 3.x executable.'
}

Write-Host $version
$password = [guid]::NewGuid().ToString('N')
$results = foreach ($resource in 'NullableCredentialProbe', 'RequiredCredentialProbe', 'OptionalCredentialProbe')
{
    $resourceType = "$resource/$resource"
    foreach ($inputKind in 'Omitted', 'Null', 'Credential')
    {
        $path = Join-Path $workingDirectory "$resource$inputKind.state"
        $requestedState = if ($inputKind -eq 'Credential') { 'Credential' } else { 'Null' }
        $desired = @{ path = $path }

        if ($inputKind -eq 'Credential')
        {
            $desired.credential = @{ username = 'DscDiagnosticUser'; password = $password }
        }
        elseif ($inputKind -eq 'Null')
        {
            $desired.credential = $null
        }

        $json = $desired | ConvertTo-Json -Compress
        $diagnosticPath = "$path.stderr"
        $env:DSC_CREDENTIAL_DIAGNOSTIC_EXPORT_PATH = $path
        $result = [ordered] @{
            Resource = $resource
            Input = $inputKind
            Set = 'Not run'
            Test = 'Not run'
            Get = 'Not run'
            Export = 'Not run'
            Methods = ''
            Errors = ''
        }

        foreach ($operation in 'Set', 'Test', 'Get', 'Export')
        {
            if ($operation -eq 'Export' -and $result.Set -ne 'Success')
            {
                continue
            }

            $arguments = @('resource', $operation.ToLowerInvariant(), '--resource', $resourceType, '--output-format', 'json')
            if ($operation -eq 'Export')
            {
                $output = & $DscPath @arguments 2> $diagnosticPath
            }
            else
            {
                $inputJson = if ($operation -eq 'Get') { @{ path = $path } | ConvertTo-Json -Compress } else { $json }
                $output = $inputJson | & $DscPath @arguments --file - 2> $diagnosticPath
            }

            $exitCode = $LASTEXITCODE
            if ($exitCode -ne 0)
            {
                $result[$operation] = 'Rejected'
                $diagnostics = Get-Content -LiteralPath $diagnosticPath -Raw
                $category = if ($diagnostics -match 'Schema:') { 'Schema' } elseif ($diagnostics -match 'Credential object') { 'Credential conversion' } else { 'Other' }
                $result.Errors += "$operation (exit $exitCode, $category) "
                continue
            }

            # Validate the result without sending any input or raw output to the job log.
            $observed = $output | ConvertFrom-Json
            $isValid = switch ($operation)
            {
                'Set'
                {
                    (Test-Path -LiteralPath $path) -and
                        (Get-Content -LiteralPath $path -Raw) -ceq $requestedState -and
                        $observed.afterState.credential -eq $null
                }
                'Test' { $observed.inDesiredState -eq $true -and $null -eq $observed.actualState.credential }
                'Get' { $observed.actualState.path -ceq $path -and $observed.actualState.credentialState -ceq $requestedState -and $null -eq $observed.actualState.credential }
                'Export'
                {
                    $observed.resources.Count -eq 1 -and $observed.resources[0].type -ieq $resourceType -and
                        $observed.resources[0].properties.path -ceq $path -and
                        $null -eq $observed.resources[0].properties.credential -and
                        $output -notmatch ([regex]::Escape($password)) -and $output -notmatch 'DscDiagnosticUser'
                }
            }

            $result[$operation] = if ($isValid) { 'Success' } else { 'Unexpected state' }
        }

        if (Test-Path -LiteralPath "$path.calls")
        {
            $calls = @(Get-Content -LiteralPath "$path.calls")
            $result.Methods = $calls -join ', '
        }

        $row = [PSCustomObject] $result
        Write-Host ($row | ConvertTo-Json -Compress)
        $row
    }
}

$control = $results | Where-Object { $_.Resource -eq 'OptionalCredentialProbe' -and $_.Input -eq 'Credential' }
if ($control.Set -ne 'Success' -or $control.Test -ne 'Success' -or $control.Get -ne 'Success' -or $control.Export -ne 'Success' -or
    $control.Methods -notmatch 'Set Credential' -or $control.Methods -notmatch 'Test Credential' -or
    $control.Methods -notmatch 'Get' -or $control.Methods -notmatch 'Export')
{
    throw 'The DSC v3 control did not successfully exercise all four resource operations.'
}
