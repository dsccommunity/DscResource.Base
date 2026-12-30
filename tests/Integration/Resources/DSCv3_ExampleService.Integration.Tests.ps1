[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param ()

BeforeDiscovery {
    $script:dscResourceFriendlyName = 'ExampleService'
}

Describe "$($script:dscResourceFriendlyName)_Integration" -Tag 'Logging' -Skip:($PSVersionTable.PSEdition -ne 'Core') {
    BeforeAll {
        $script:dscResourceFriendlyName = 'ExampleService'
        $resourceType = "$script:dscResourceFriendlyName/$script:dscResourceFriendlyName"
        $previousModulePath = $env:PSModulePath
        $fixtures = Resolve-Path -Path "$PSScriptRoot/../Fixtures" -ErrorAction 'Stop'
        $env:PSModulePath = $fixtures.Path + [System.IO.Path]::PathSeparator + $previousModulePath

        # dsc computes the key, so the complete value is not in the configuration.
        $mockApiKeyStart = [System.Guid]::NewGuid().ToString()
        $mockApiKeyEnd = [System.Guid]::NewGuid().ToString()
        $mockApiKey = $mockApiKeyStart + $mockApiKeyEnd

        function Get-DscTraceMessage
        {
            param
            (
                [Parameter(Mandatory = $true)]
                [ValidateSet('test', 'set')]
                [System.String]
                $Operation,

                [Parameter()]
                [System.String]
                $TraceLevel
            )

            $configuration = @{
                '$schema' = 'https://aka.ms/dsc/schemas/v3/bundled/config/document.json'
                resources = @(
                    @{
                        name       = 'Spooler'
                        type       = $resourceType
                        properties = @{
                            name        = 'Spooler'
                            startupType = 'Automatic'
                            apiKey      = "[concat('$mockApiKeyStart', '$mockApiKeyEnd')]"
                        }
                    }
                )
            } | ConvertTo-Json -Depth 5 -ErrorAction 'Stop'

            $arguments = @('--trace-format', 'json')

            if ($TraceLevel)
            {
                $arguments += @('--trace-level', $TraceLevel)
            }

            $output = $configuration |
                dsc @arguments config $Operation --file - --output-format json 2>&1

            $LASTEXITCODE | Should-Be -Expected 0 -Because ($output -join [System.Environment]::NewLine)

            # Show the trace in the log of the pipeline, so it can be confirmed visually.
            Write-Host -Object ('> dsc {0} config {1}' -f ($arguments -join ' '), $Operation)

            # dsc writes each trace message to the error stream as one line of JSON.
            foreach ($line in $output)
            {
                if ($line -isnot [System.Management.Automation.ErrorRecord])
                {
                    continue
                }

                $trace = $line.ToString() | ConvertFrom-Json -ErrorAction 'Stop'

                $message = '{0}: {1}' -f $trace.level, ($trace.fields.message -replace '^PID \d+: ')

                Write-Host -Object ('  {0}' -f $message)

                $message
            }
        }
    }

    AfterAll {
        $env:PSModulePath = $previousModulePath
    }

    Context 'When DSC tests a service without a trace level' {
        It 'Should not show any message of the resource' {
            $messages = Get-DscTraceMessage -Operation 'test'

            # dsc can show no message at all, and Should-All fails on an empty collection.
            $resourceMessages = @($messages | Where-Object -FilterScript { $_ -match '\((RB|ES)\d{4}\)' })

            $resourceMessages.Count | Should-Be -Expected 0 -Because ($resourceMessages -join [System.Environment]::NewLine)
        }
    }

    Context 'When DSC tests a service with trace level info' {
        It 'Should only name the properties that are not in the desired state' {
            $messages = Get-DscTraceMessage -Operation 'test' -TraceLevel 'info'

            $messages | Should-ContainCollection -Expected @(
                "INFO: The property 'StartupType' of resource 'ExampleService' is not in the desired state. (RB0017)"
                "INFO: The property 'ApiKey' of resource 'ExampleService' is not in the desired state. (RB0017)"
            ) -IgnoreOrder

            $messages | Should-All { $_ | Should-NotMatchString -Expected '^(DEBUG|TRACE)' }
        }
    }

    Context 'When DSC tests a service with trace level debug' {
        It 'Should show the verbose messages of the base class and the resource' {
            $messages = Get-DscTraceMessage -Operation 'test' -TraceLevel 'debug'

            $messages | Should-ContainCollection -Expected @(
                'DEBUG: Getting the current state for resource ''ExampleService'' using the key property ''{"Name":"Spooler"}''. (RB0001)'
                "DEBUG: Reading the service 'Spooler'. (ES0001)"
                'DEBUG: The current state is not the desired state. (RB0004)'
            ) -IgnoreOrder

            # Debug messages are only shown with trace level trace.
            $messages | Should-All { $_ | Should-NotMatchString -Expected 'RB0002|service table' }
        }
    }

    Context 'When DSC tests a service with trace level trace' {
        It 'Should also show the debug messages of the base class and the resource' {
            $messages = Get-DscTraceMessage -Operation 'test' -TraceLevel 'trace'

            $messages | Should-ContainCollection -Expected @(
                "TRACE: Determining the current state for resource 'ExampleService'. (RB0002)"
                "DEBUG: Reading the service 'Spooler'. (ES0001)"
                "TRACE: Looking up 'Spooler' in the service table."
            ) -IgnoreOrder
        }
    }

    Context 'When DSC sets a service with trace level debug' {
        It 'Should name the properties to set without disclosing the computed secret' {
            $messages = Get-DscTraceMessage -Operation 'set' -TraceLevel 'debug'

            $messages | Should-ContainCollection -Expected @(
                "DEBUG: The property 'StartupType' will be set. (RB0018)"
                "DEBUG: The property 'ApiKey' will be set. (RB0018)"
                "INFO: Changing the startup type of the service 'Spooler'. (ES0003)"
                "WARN: The service 'Spooler' can take a minute to start. (ES0004)"
            ) -IgnoreOrder

            ($messages -join [System.Environment]::NewLine).Contains($mockApiKey) | Should-BeFalse
        }
    }
}
