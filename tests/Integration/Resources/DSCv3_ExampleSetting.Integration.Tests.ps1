[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param ()

BeforeDiscovery {
    $script:dscResourceFriendlyName = 'ExampleSetting'
}

Describe "$($script:dscResourceFriendlyName)_Integration" -Tag 'Export' -Skip:($PSVersionTable.PSEdition -ne 'Core') {
    BeforeAll {
        $script:dscResourceFriendlyName = 'ExampleSetting'
        $resourceType = "$script:dscResourceFriendlyName/$script:dscResourceFriendlyName"
        $previousModulePath = $env:PSModulePath
        $fixtures = Resolve-Path -Path "$PSScriptRoot/../Fixtures" -ErrorAction 'Stop'
        $env:PSModulePath = $fixtures.Path + [System.IO.Path]::PathSeparator + $previousModulePath
    }

    AfterAll {
        $env:PSModulePath = $previousModulePath
    }

    Context 'When DSC exports all settings' {
        It 'Should include every setting with explicit nulls for mandatory secrets' {
            $output = dsc resource export --resource $resourceType --output-format json 2>&1
            $exitCode = $LASTEXITCODE

            $exitCode | Should-Be 0
            $json = $output | Where-Object -FilterScript { $_ -is [System.String] } -ErrorAction 'Stop'
            try
            {
                $document = $json | ConvertFrom-Json -ErrorAction 'Stop'
            }
            catch
            {
                # A parser error can include part of the exported configuration.
                throw 'DSC returned invalid JSON during export.'
            }

            $document.resources.Count | Should-Be 3

            foreach ($entry in $document.resources)
            {
                $entry.type | Should-Be $resourceType
                $properties = $entry.properties

                foreach ($name in @('RunAsCredential', 'Token', 'Accounts'))
                {
                    $properties.PSObject.Properties[$name] | Should-NotBeNull -Because "$name is mandatory"
                    Should-BeNull -Actual $properties.$name -Because "$name must export as null"
                }

                # Some adapter versions omit optional properties with null values.
                Should-BeNull -Actual $properties.Credential
            }

            $settings = $document.resources.properties
            $retries = $settings | Where-Object -Property Name -EQ 'Retries' -ErrorAction 'Stop'
            ($retries | Where-Object -Property Group -EQ 'Mail' -ErrorAction 'Stop').Value | Should-Be 3
            ($retries | Where-Object -Property Group -EQ 'Web' -ErrorAction 'Stop').Value | Should-Be 0
            $timeout = $settings | Where-Object -Property Name -EQ 'Timeout' -ErrorAction 'Stop'
            $timeout.Group | Should-Be 'Web'
            $timeout.Value | Should-Be 30
        }
    }

    Context 'When DSC exports retry settings with a connection credential' {
        It 'Should return only matching settings without disclosing any supplied secrets' {
            $mockUserName = [System.Guid]::NewGuid().ToString()
            $mockPassword = [System.Guid]::NewGuid().ToString()
            $mockCredential = @{
                username = $mockUserName
                password = $mockPassword
            }
            $filter = @{
                name            = 'Retries'
                credential      = $mockCredential
                runAsCredential = $mockCredential
                token           = $mockPassword
            } | ConvertTo-Json -Compress -ErrorAction 'Stop'

            # Keep credentials out of command arguments and capture diagnostics for the disclosure checks.
            $output = $filter |
                dsc resource export --resource $resourceType --output-format json --file - 2>&1
            $exitCode = $LASTEXITCODE

            $messages = $output -join [System.Environment]::NewLine
            $messages.Contains($mockUserName) | Should-BeFalse
            $messages.Contains($mockPassword) | Should-BeFalse
            $exitCode | Should-Be 0
            $json = $output | Where-Object -FilterScript { $_ -is [System.String] } -ErrorAction 'Stop'
            try
            {
                $document = $json | ConvertFrom-Json -ErrorAction 'Stop'
            }
            catch
            {
                # A parser error can include part of the exported configuration.
                throw 'DSC returned invalid JSON during export.'
            }

            $document.resources.Count | Should-Be 2

            foreach ($entry in $document.resources)
            {
                $entry.type | Should-Be $resourceType
                $properties = $entry.properties

                foreach ($name in @('RunAsCredential', 'Token', 'Accounts'))
                {
                    $properties.PSObject.Properties[$name] | Should-NotBeNull -Because "$name is mandatory"
                    Should-BeNull -Actual $properties.$name -Because "$name must export as null"
                }

                # Some adapter versions omit optional properties with null values.
                Should-BeNull -Actual $properties.Credential
            }

            $settings = $document.resources.properties
            $retries = $settings | Where-Object -Property Name -EQ 'Retries' -ErrorAction 'Stop'
            ($retries | Where-Object -Property Group -EQ 'Mail' -ErrorAction 'Stop').Value | Should-Be 3
            ($retries | Where-Object -Property Group -EQ 'Web' -ErrorAction 'Stop').Value | Should-Be 0
        }
    }
}
