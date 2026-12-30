[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param ()

BeforeDiscovery {
    $script:dscResourceFriendlyName = 'ExampleGroup'
}

Describe "$($script:dscResourceFriendlyName)_Integration" -Tag 'Purge' -Skip:($PSVersionTable.PSEdition -ne 'Core') {
    BeforeAll {
        $script:dscResourceFriendlyName = 'ExampleGroup'
        $resourceType = "$script:dscResourceFriendlyName/$script:dscResourceFriendlyName"
        $previousModulePath = $env:PSModulePath
        $fixtures = Resolve-Path -Path "$PSScriptRoot/../Fixtures" -ErrorAction 'Stop'
        $env:PSModulePath = $fixtures.Path + [System.IO.Path]::PathSeparator + $previousModulePath

        function Invoke-DscConfig
        {
            param
            (
                [Parameter(Mandatory = $true)]
                [ValidateSet('set', 'test')]
                [System.String]
                $Operation,

                [Parameter(Mandatory = $true)]
                [System.Collections.Hashtable]
                $Property
            )

            $configuration = @{
                '$schema' = 'https://aka.ms/dsc/schemas/v3/bundled/config/document.json'
                resources = @(
                    @{
                        name       = 'Example group'
                        type       = $resourceType
                        properties = $Property
                    }
                )
            } | ConvertTo-Json -Depth 5 -ErrorAction 'Stop'

            $output = $configuration |
                dsc config $Operation --file - --output-format json 2>&1

            $LASTEXITCODE | Should-Be -Expected 0 -Because ($output -join [System.Environment]::NewLine)

            $output |
                Where-Object -FilterScript { $_ -is [System.String] } |
                ConvertFrom-Json -ErrorAction 'Stop'
        }
    }

    AfterAll {
        $env:PSModulePath = $previousModulePath
    }

    BeforeEach {
        $filePath = Join-Path -Path $TestDrive -ChildPath 'ExampleGroup.txt'
        Set-Content -Path $filePath -Value @('alice', 'bob', 'mallory')
    }

    Context 'When the configuration omits _purge' {
        It 'Should be in the desired state with a member that is not listed' {
            $document = Invoke-DscConfig -Operation 'test' -Property @{
                path    = $filePath
                members = @('alice', 'bob')
            }

            $document.results[0].result.inDesiredState | Should-BeTrue
        }

        It 'Should add a missing member and keep the others' {
            $null = Invoke-DscConfig -Operation 'set' -Property @{
                path    = $filePath
                members = @('alice', 'carol')
            }

            Get-Content -Path $filePath | Should-BeCollection -Expected @('alice', 'bob', 'mallory', 'carol')
        }
    }

    Context 'When the configuration sets _purge to true' {
        It 'Should remove the members that are not listed and then be in the desired state' {
            $property = @{
                path    = $filePath
                members = @('alice', 'bob')
                _purge  = $true
            }

            $document = Invoke-DscConfig -Operation 'test' -Property $property
            $document.results[0].result.inDesiredState | Should-BeFalse

            $document = Invoke-DscConfig -Operation 'set' -Property $property

            Get-Content -Path $filePath | Should-BeCollection -Expected @('alice', 'bob')
            Should-BeNull -Actual $document.results[0].result.afterState._purge

            $document = Invoke-DscConfig -Operation 'test' -Property $property
            $document.results[0].result.inDesiredState | Should-BeTrue
        }

        It 'Should remove every member for an empty list' {
            $null = Invoke-DscConfig -Operation 'set' -Property @{
                path    = $filePath
                members = @()
                _purge  = $true
            }

            Get-Content -Path $filePath | Should-BeCollection -Count 0
        }
    }
}
