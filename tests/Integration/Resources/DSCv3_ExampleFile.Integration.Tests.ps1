[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param ()

BeforeDiscovery {
    $script:dscResourceFriendlyName = 'ExampleFile'
}

Describe "$($script:dscResourceFriendlyName)_Integration" -Tag 'Exist' -Skip:($PSVersionTable.PSEdition -ne 'Core') {
    BeforeAll {
        $script:dscResourceFriendlyName = 'ExampleFile'
        $resourceType = "$script:dscResourceFriendlyName/$script:dscResourceFriendlyName"
        $previousModulePath = $env:PSModulePath
        $fixtures = Resolve-Path -Path "$PSScriptRoot/../Fixtures" -ErrorAction 'Stop'
        $env:PSModulePath = $fixtures.Path + [System.IO.Path]::PathSeparator + $previousModulePath

        function Invoke-DscConfigSet
        {
            param
            (
                [Parameter(Mandatory = $true)]
                [System.Collections.Hashtable]
                $Property
            )

            $configuration = @{
                '$schema' = 'https://aka.ms/dsc/schemas/v3/bundled/config/document.json'
                resources = @(
                    @{
                        name       = 'Example file'
                        type       = $resourceType
                        properties = $Property
                    }
                )
            } | ConvertTo-Json -Depth 5 -ErrorAction 'Stop'

            $output = $configuration |
                dsc config set --file - --output-format json 2>&1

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
        $filePath = Join-Path -Path $TestDrive -ChildPath 'Example.txt'
        Remove-Item -Path $filePath -ErrorAction 'Ignore'
    }

    Context 'When the file is missing and the configuration omits _exist' {
        It 'Should create the file and report that it exists' {
            $document = Invoke-DscConfigSet -Property @{
                path    = $filePath
                content = 'Hello'
            }

            Get-Content -Path $filePath -Raw | Should-Be -Expected 'Hello'
            $document.results[0].result.beforeState._exist | Should-BeFalse
            $document.results[0].result.afterState._exist | Should-BeTrue
        }
    }

    Context 'When the file exists and the configuration sets _exist to false' {
        BeforeEach {
            Set-Content -Path $filePath -Value 'Hello' -NoNewline
        }

        It 'Should remove the file and report that it no longer exists' {
            $document = Invoke-DscConfigSet -Property @{
                path    = $filePath
                content = 'Ignored when removing'
                _exist  = $false
            }

            Test-Path -Path $filePath | Should-BeFalse
            $document.results[0].result.beforeState._exist | Should-BeTrue
            $document.results[0].result.afterState._exist | Should-BeFalse
        }
    }

    Context 'When the file is missing and the configuration sets _exist to false with content' {
        It 'Should keep the file absent without creating it' {
            $document = Invoke-DscConfigSet -Property @{
                path    = $filePath
                content = 'Should not be written'
                _exist  = $false
            }

            Test-Path -Path $filePath | Should-BeFalse
            $document.results[0].result.beforeState._exist | Should-BeFalse
            $document.results[0].result.afterState._exist | Should-BeFalse
        }
    }
}
