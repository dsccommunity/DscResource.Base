[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param ()

BeforeDiscovery {
    try
    {
        if (-not (Get-Module -Name 'DscResource.Test'))
        {
            # Assumes dependencies has been resolved, so if this module is not available, run 'noop' task.
            if (-not (Get-Module -Name 'DscResource.Test' -ListAvailable))
            {
                # Redirect all streams to $null, except the error stream (stream 2)
                & "$PSScriptRoot/../../build.ps1" -Tasks 'noop' 2>&1 4>&1 5>&1 6>&1 > $null
            }

            # If the dependencies has not been resolved, this will throw an error.
            Import-Module -Name 'DscResource.Test' -Force -ErrorAction 'Stop'
        }
    }
    catch [System.IO.FileNotFoundException]
    {
        throw 'DscResource.Test module dependency not found. Please run ".\build.ps1 -ResolveDependency -Tasks build" first.'
    }
}

Describe 'ResourceBase' {
    Context 'When a resource supports export' {
        BeforeAll {
            $module = Import-Module -Name "$PSScriptRoot/Fixtures/ExampleSetting/ExampleSetting.psm1" -PassThru
            $resourceType = & $module { [ExampleSetting] }
        }

        AfterAll {
            $module | Remove-Module -Force
        }

        It 'Should return all settings as instances of the concrete resource' {
            $settings = $resourceType::Export()

            $settings.GetType() | Should -Be $resourceType.MakeArrayType()
            $settings | Should -HaveCount 3
            $settings.Group | Should -Contain 'Mail'
            $settings.Group | Should -Contain 'Web'
        }

        It 'Should match one key across groups and read the actual value' {
            $filter = $resourceType::new()
            $filter.Name = 'Retries'
            $filter.Value = 42
            $filter.Credential = [PSCredential]::new('ExampleLogin', [SecureString]::new())

            $settings = $resourceType::Export($filter)

            $settings | Should -HaveCount 2
            ($settings | Where-Object -Property Group -EQ 'Mail').Value | Should -Be 3
            ($settings | Where-Object -Property Group -EQ 'Web').Value | Should -Be 0

            foreach ($setting in $settings)
            {
                $setting.Credential | Should -BeNullOrEmpty
            }

            $filter.Value | Should -Be 42
            $filter.Credential.UserName | Should -BeExactly 'ExampleLogin'
        }

        It 'Should apply both keys and keep the result in an array' {
            $filter = $resourceType::new()
            $filter.Group = 'Web'
            $filter.Name = 'Retries'

            $settings = $resourceType::Export($filter)

            $settings.GetType() | Should -Be $resourceType.MakeArrayType()
            $settings | Should -HaveCount 1
            $settings[0].Group | Should -Be 'Web'
            $settings[0].Name | Should -Be 'Retries'
        }

        It 'Should return an empty array for an unmatched group' {
            $filter = $resourceType::new()
            $filter.Group = 'Missing'

            $settings = $resourceType::Export($filter)

            $settings.GetType() | Should -Be $resourceType.MakeArrayType()
            $settings.Length | Should -Be 0
        }
    }
}
