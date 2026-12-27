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
    BeforeAll {
        $modulePath = "$PSScriptRoot/Fixtures/ExampleSetting/ExampleSetting.psm1"
        $module = Import-Module -Name $modulePath -PassThru -ErrorAction 'Stop'
        $resourceType = & $module { [ExampleSetting] }
    }

    AfterAll {
        $module | Remove-Module -Force -ErrorAction 'Stop'
    }

    Context 'When managing the Web retry setting' {
        BeforeEach {
            $originalSettings = $resourceType::settings
            $storedSettings = @{
                Web  = @{
                    Retries = @{
                        Value   = 0
                        Enabled = $true
                        Hidden  = $true
                    }
                    Timeout = @{
                        Value   = 30
                        Enabled = $true
                        Hidden  = $false
                    }
                }
                Mail = @{
                    Retries = @{
                        Value   = 3
                        Enabled = $false
                        Hidden  = $false
                    }
                }
            }

            $resourceType::settings = $storedSettings
            $resource = $resourceType::new()
            $resource.Group = 'Web'
            $resource.Name = 'Retries'
            $resource.Enabled = $true
        }

        AfterEach {
            $resourceType::settings = $originalSettings
        }

        Context 'When reading a setting with a different desired value' {
            It 'Should return the current value and keys from Get() and preserve the desired value' {
                $resource.Value = 5

                $current = $resource.Get()

                Should-HaveType -Actual $current -Expected $resourceType
                $current.Group | Should-Be -Expected 'Web'
                $current.Name | Should-Be -Expected 'Retries'
                $current.Value | Should-Be -Expected 0
                $current.Enabled | Should-BeTrue
                $current.Hidden | Should-BeTrue
                $current.Ensure.ToString() | Should-Be -Expected 'Present'
                $current.Reasons | Should-BeCollection -Count 1
                $current.Reasons[0].Code | Should-Be -Expected 'ExampleSetting:ExampleSetting:Value'
                $current.Reasons[0].Phrase | Should-Be -Expected 'The property Value should be 5, but was 0'
                $resource.Value | Should-Be -Expected 5
            }
        }

        Context 'When the current value differs from the desired value' {
            It 'Should return false from Test() without writing the setting' {
                $resource.Value = 5

                $resource.Test() | Should-BeFalse

                $resource.WriteCount | Should-Be -Expected 0
                $storedSettings.Web.Retries.Value | Should-Be -Expected 0
            }
        }

        Context 'When the current value matches the desired value' {
            It 'Should return true from Test() without writing the setting' {
                $resource.Value = 0

                $resource.Test() | Should-BeTrue

                $resource.WriteCount | Should-Be -Expected 0
                $storedSettings.Web.Retries.Value | Should-Be -Expected 0
            }
        }

        Context 'When the caller supplies stale read-only properties' {
            It 'Should report the actual metadata and ignore read-only differences' {
                $resource.Value = 0
                $resource.IsDefault = $false
                $resource.DisplayName = 'Old name'
                $resource.Reasons = @(
                    @{
                        Code   = 'ExampleSetting:ExampleSetting:Value'
                        Phrase = 'Previous mismatch'
                    }
                )

                $current = $resource.Get()

                $current.IsDefault | Should-BeTrue
                $current.DisplayName | Should-Be -Expected 'Web/Retries'
                $current.Reasons.GetType().Name | Should-Be -Expected 'ExampleSettingReason[]'
                $current.Reasons.Length | Should-Be -Expected 0
                $resource.Test() | Should-BeTrue
                $resource.Set()
                $resource.WriteCount | Should-Be -Expected 0
            }
        }

        Context 'When both Boolean properties are explicitly false' {
            It 'Should report both differences and apply false to the mandatory and optional properties' {
                $resource.Value = 0
                $resource.Enabled = $false
                $resource.Hidden = $false

                $current = $resource.Get()

                $current.Reasons | Should-BeCollection -Count 2
                $current.Reasons.Code | Should-ContainCollection -IgnoreOrder -Expected @(
                    'ExampleSetting:ExampleSetting:Enabled'
                    'ExampleSetting:ExampleSetting:Hidden'
                )
                $resource.Test() | Should-BeFalse

                $resource.Set()

                $storedSettings.Web.Retries.Enabled | Should-BeFalse
                $storedSettings.Web.Retries.Hidden | Should-BeFalse
                $storedSettings.Web.Retries.Value | Should-Be -Expected 0
                $resource.Test() | Should-BeTrue
                $resource.Get().Reasons.Length | Should-Be -Expected 0
            }
        }

        BeforeDiscovery {
            $creationCases = @(
                @{ TargetGroup = 'Web' }
                @{ TargetGroup = 'Worker' }
            )
        }

        Context 'When the requested setting is missing' {
            It 'Should create <TargetGroup>/Delay only once with the default Ensure' -ForEach $creationCases {
                $resource.Group = $TargetGroup
                $resource.Name = 'Delay'
                $resource.Value = 10

                $missing = $resource.Get()

                $missing.Group | Should-Be -Expected $TargetGroup
                $missing.Name | Should-Be -Expected 'Delay'
                $missing.Ensure.ToString() | Should-Be -Expected 'Absent'
                $missing.Reasons.Code | Should-ContainCollection -Expected 'ExampleSetting:ExampleSetting:Ensure'
                $resource.Test() | Should-BeFalse

                $resource.Set()

                $storedSettings[$TargetGroup].Delay.Value | Should-Be -Expected 10
                $created = $resource.Get()
                $created.Ensure.ToString() | Should-Be -Expected 'Present'
                $created.Value | Should-Be -Expected 10
                $created.Enabled | Should-BeTrue
                $created.Hidden | Should-BeFalse
                $created.Reasons.Length | Should-Be -Expected 0
                $resource.Test() | Should-BeTrue

                $resource.Set()
                $resource.WriteCount | Should-Be -Expected 1
            }
        }

        Context 'When an existing setting should be absent' {
            It 'Should report only the Ensure difference and remove the setting only once' {
                $resource.Ensure = 'Absent'
                $resource.Value = 5

                $current = $resource.Get()

                $current.Ensure.ToString() | Should-Be -Expected 'Present'
                $current.Reasons | Should-BeCollection -Count 1
                $current.Reasons[0].Code | Should-Be -Expected 'ExampleSetting:ExampleSetting:Ensure'
                $resource.Test() | Should-BeFalse

                $resource.Set()

                $storedSettings.Web.ContainsKey('Retries') | Should-BeFalse
                $resource.Get().Ensure.ToString() | Should-Be -Expected 'Absent'
                $resource.Test() | Should-BeTrue

                $resource.Set()
                $resource.WriteCount | Should-Be -Expected 1
            }
        }

        Context 'When applying the same desired value twice' {
            It 'Should update only the targeted setting and skip the write on a second Set()' {
                $resource.Value = 5

                $resource.Set()

                $resource.WriteCount | Should-Be -Expected 1
                $storedSettings.Web.Retries.Value | Should-Be -Expected 5
                $storedSettings.Web.Retries.Enabled | Should-BeTrue
                $storedSettings.Web.Retries.Hidden | Should-BeTrue
                $storedSettings.Mail.Retries.Value | Should-Be -Expected 3
                $storedSettings.Mail.Retries.Enabled | Should-BeFalse
                $storedSettings.Mail.Retries.Hidden | Should-BeFalse
                $storedSettings.Web.Timeout.Value | Should-Be -Expected 30
                $storedSettings.Web.Timeout.Enabled | Should-BeTrue
                $storedSettings.Web.Timeout.Hidden | Should-BeFalse
                $resource.Get().Value | Should-Be -Expected 5
                $resource.Test() | Should-BeTrue

                $resource.Set()

                $resource.WriteCount | Should-Be -Expected 1
            }
        }
    }

    Context 'When a resource supports export' {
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
            $settings | Should-Any { $_.Group -eq 'Mail' -and $_.Name -eq 'Retries' -and $_.Value -eq 3 }
            $settings | Should-Any { $_.Group -eq 'Web' -and $_.Name -eq 'Retries' -and $_.Value -eq 0 }

            $settings | Should-All {
                Should-BeNull -Actual $_.Credential
                Should-BeNull -Actual $_.RunAsCredential
                Should-BeNull -Actual $_.Token
                Should-BeNull -Actual $_.Accounts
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
