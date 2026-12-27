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
            $modulePath = "$PSScriptRoot/Fixtures/ExampleSetting/ExampleSetting.psm1"
            $module = Import-Module -Name $modulePath -PassThru -ErrorAction 'Stop'
            $resourceType = & $module { [ExampleSetting] }
        }

        AfterAll {
            $module | Remove-Module -Force -ErrorAction 'Stop'
        }

        It 'Should return all settings as instances of the concrete resource' {
            $settings = $resourceType::Export()

            Should-HaveType -Actual $settings -Expected $resourceType.MakeArrayType()
            $settings | Should-BeCollection -Count 3
            $settings.Group | Should-ContainCollection -Expected 'Mail'
            $settings.Group | Should-ContainCollection -Expected 'Web'
        }

        It 'Should match one key across groups and read the actual value' {
            $filter = $resourceType::new()
            $filter.Name = 'Retries'
            $mockUserName = [System.Guid]::NewGuid().ToString()
            $mockPassword = [System.Guid]::NewGuid().ToString()
            $mockSecureString = ConvertTo-SecureString -String $mockPassword -AsPlainText -Force -ErrorAction 'Stop'
            $filter.Credential = [PSCredential]::new($mockUserName, $mockSecureString)
            $filter.RunAsCredential = $filter.Credential

            $settings = $resourceType::Export($filter)

            $settings | Should-BeCollection -Count 2
            ($settings | Where-Object -Property Group -EQ 'Mail').Value | Should-Be -Expected 3
            ($settings | Where-Object -Property Group -EQ 'Web').Value | Should-Be -Expected 0

            foreach ($setting in $settings)
            {
                Should-BeNull -Actual $setting.Credential
                Should-BeNull -Actual $setting.RunAsCredential
                Should-BeNull -Actual $setting.Token
                Should-BeNull -Actual $setting.Accounts
            }

            $filter.Credential.UserName | Should-BeString -CaseSensitive -Expected $mockUserName
            $filter.RunAsCredential.UserName | Should-BeString -CaseSensitive -Expected $mockUserName
        }

        It 'Should reject a name lookup across groups without a connection credential' {
            $filter = $resourceType::new()
            $filter.Name = 'Retries'

            $null = { $resourceType::Export($filter) } | Should-Throw
        }

        It 'Should reject a Value filter even if the group matches' {
            $filter = $resourceType::new()
            $filter.Group = 'Web'
            $filter.Value = 0

            $null = { $resourceType::Export($filter) } | Should-Throw
        }

        It 'Should reject an empty group instead of searching all groups' {
            $filter = $resourceType::new()
            $filter.Group = ''
            $filter.Name = 'Retries'

            $null = { $resourceType::Export($filter) } | Should-Throw
        }

        It 'Should reject a name that contains only spaces' {
            $filter = $resourceType::new()
            $filter.Name = ' '

            $null = { $resourceType::Export($filter) } | Should-Throw
        }

        It 'Should apply both keys and keep the result in an array' {
            $filter = $resourceType::new()
            $filter.Group = 'Web'
            $filter.Name = 'Retries'

            $settings = $resourceType::Export($filter)

            Should-HaveType -Actual $settings -Expected $resourceType.MakeArrayType()
            $settings | Should-BeCollection -Count 1
            $settings[0].Group | Should-Be -Expected 'Web'
            $settings[0].Name | Should-Be -Expected 'Retries'
        }

        It 'Should return an empty array for an unmatched group' {
            $filter = $resourceType::new()
            $filter.Group = 'Missing'

            $settings = $resourceType::Export($filter)

            Should-HaveType -Actual $settings -Expected $resourceType.MakeArrayType()
            $settings.Length | Should-Be -Expected 0
        }
    }
}
