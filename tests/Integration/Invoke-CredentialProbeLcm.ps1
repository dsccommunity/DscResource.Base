<#
    .SYNOPSIS
        Records the outcome of compiling and applying class-based DSC
        configurations with each credential declaration and value.

    .EXAMPLE
        ./tests/Integration/Invoke-CredentialProbeLcm.ps1
#>
#Requires -Version 5.1

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

if ($PSVersionTable.PSEdition -ne 'Desktop')
{
    throw 'Run this diagnostic through Windows PowerShell 5.1.'
}

Import-Module -Name 'PSDesiredStateConfiguration' -ErrorAction 'Stop'
$modulePath = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell/Modules'
& "$PSScriptRoot/Install-CredentialProbe.ps1" -ModulePath $modulePath

$workingDirectory = Join-Path -Path $env:AGENT_TEMPDIRECTORY -ChildPath 'dsc-credential-lcm'
$null = New-Item -Path $workingDirectory -ItemType Directory -Force
$configurationData = @{
    AllNodes = @(
        @{
            NodeName = 'localhost'

            # The worker is disposable and this random value belongs to no account.
            PSDscAllowPlainTextPassword = $true
        }
    )
}
$password = [guid]::NewGuid().ToString('N')
$disposableCredential = [PSCredential]::new('DscDiagnosticUser', (ConvertTo-SecureString $password -AsPlainText -Force))
$results = foreach ($resource in 'NullableCredentialProbe', 'RequiredCredentialProbe', 'OptionalCredentialProbe')
{
    foreach ($inputKind in 'Omitted', 'Null', 'Credential')
    {
        $name = "$resource$inputKind"
        $mofDirectory = Join-Path $workingDirectory $name
        $resultPath = Join-Path $workingDirectory "$name.state"
        $requestedState = if ($inputKind -eq 'Credential') { 'Credential' } else { 'Null' }
        $credentialLine = switch ($inputKind)
        {
            'Null' { 'Credential = $null' }
            'Credential' { 'Credential = $DiagnosticCredential' }
        }

        $configuration = @"
Configuration $name
{
    param ([string] `$ResultPath, [PSCredential] `$DiagnosticCredential)

    Import-DscResource -ModuleName '$resource' -Name '$resource'

    Node 'localhost'
    {
        $resource Probe
        {
            Path = `$ResultPath
            $credentialLine
        }
    }
}
"@
        $result = [ordered] @{
            Resource = $resource
            Input = $inputKind
            Compile = 'Not run'
            Apply = 'Not run'
            Test = 'Not run'
            Get = 'Not run'
            Methods = ''
            Error = ''
        }

        try
        {
            . ([scriptblock]::Create($configuration))
            $null = & $name -OutputPath $mofDirectory -ConfigurationData $configurationData -ResultPath $resultPath -DiagnosticCredential $disposableCredential
            if (Test-Path -LiteralPath "$mofDirectory/localhost.mof")
            {
                $result.Compile = 'Success'
            }
            else
            {
                $result.Compile = 'Rejected (no MOF)'
            }
        }
        catch
        {
            $result.Compile = 'Rejected'
            $result.Error = $_.FullyQualifiedErrorId
        }

        if ($result.Compile -eq 'Success')
        {
            try
            {
                $null = Start-DscConfiguration -Path $mofDirectory -Wait -Force -ErrorAction 'Stop'
                if ((Test-Path -LiteralPath $resultPath) -and
                    (Get-Content -LiteralPath $resultPath -Raw) -ceq $requestedState)
                {
                    $result.Apply = 'Success'
                }
                else
                {
                    $result.Apply = 'Unexpected state'
                }

                try
                {
                    $testResult = Test-DscConfiguration -ErrorAction 'Stop'
                    $result.Test = if ("$testResult" -eq 'True') { 'Success' } else { 'Unexpected state' }
                }
                catch
                {
                    $result.Test = 'Rejected'
                    $result.Error = $_.FullyQualifiedErrorId
                }

                try
                {
                    $actual = Get-DscConfiguration -ErrorAction 'Stop'
                    $result.Get = if ($actual.CredentialState -ceq $requestedState) { 'Success' } else { 'Unexpected state' }
                }
                catch
                {
                    $result.Get = 'Rejected'
                    $result.Error = $_.FullyQualifiedErrorId
                }
            }
            catch
            {
                $result.Apply = 'Rejected'
                $result.Error = $_.FullyQualifiedErrorId
            }
        }

        if (Test-Path -LiteralPath "$resultPath.calls")
        {
            $calls = @(Get-Content -LiteralPath "$resultPath.calls")
            $result.Methods = $calls -join ', '
        }

        $row = [PSCustomObject] $result
        Write-Host ($row | ConvertTo-Json -Compress)
        $row
    }
}

# The credential control must demonstrate that LCM ran all three methods.
# This lets a rejection in an experimental case count as evidence.
$control = $results | Where-Object { $_.Resource -eq 'OptionalCredentialProbe' -and $_.Input -eq 'Credential' }
if ($control.Compile -ne 'Success' -or $control.Apply -ne 'Success' -or $control.Test -ne 'Success' -or
    $control.Get -ne 'Success' -or $control.Methods -notmatch 'Set Credential' -or
    $control.Methods -notmatch 'Test Credential' -or $control.Methods -notmatch 'Get')
{
    throw 'The LCM control did not compile, apply, and run all resource methods.'
}
