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

    Context 'When managing a setting identified by group and name' {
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

        Context 'When predicting the result of Set() for what-if' {
            It 'Should report the same state and changed properties as the change' {
                $resource.Value = 5
                $resource.Hidden = $false

                $predicted = $resource.GetSetResult($true)

                $resource.WriteCount | Should-Be -Expected 0
                $storedSettings.Web.Retries.Value | Should-Be -Expected 0

                $actual = $resource.GetSetResult($false)

                $resource.WriteCount | Should-Be -Expected 1
                $predicted.Item2 | Should-BeCollection -Expected @('Hidden', 'Value')
                $actual.Item2 | Should-BeCollection -Expected @('Hidden', 'Value')

                foreach ($name in @('Group', 'Name', 'Value', 'Enabled', 'Hidden', 'DisplayName'))
                {
                    $predicted.Item1.$name | Should-Be -Expected $actual.Item1.$name
                }

                $predicted.Item1.Ensure.ToString() | Should-Be -Expected 'Present'
                $predicted.Item1.Reasons.Length | Should-Be -Expected 0
                $actual.Item1.Reasons.Length | Should-Be -Expected 0
            }

            It 'Should predict only the keys and Ensure for a setting that would be removed' {
                $resource.Ensure = 'Absent'

                $predicted = $resource.GetSetResult($true)

                $resource.WriteCount | Should-Be -Expected 0
                $storedSettings.Web.ContainsKey('Retries') | Should-BeTrue
                $predicted.Item1.Group | Should-Be -Expected 'Web'
                $predicted.Item1.Name | Should-Be -Expected 'Retries'
                $predicted.Item1.Value | Should-BeNull
                $predicted.Item1.Ensure.ToString() | Should-Be -Expected 'Absent'
                $predicted.Item2 | Should-BeCollection -Expected @('Ensure')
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

        Context 'When the resource returns both keys and explicitly reports Absent' {
            It 'Should honor the reported state even though both keys suggest Present' {
                $resource.Value = 0
                $resource.Ensure = 'Absent'
                $storedSettings.Web.Retries.Ensure = $resource.Ensure

                $current = $resource.Get()

                $current.Ensure.ToString() | Should-Be -Expected 'Absent'
                $resource.Test() | Should-BeTrue
                $resource.Set()
                $resource.WriteCount | Should-Be -Expected 0
            }
        }

        Context 'When the resource provides its own reasons for a difference' {
            It 'Should keep the supplied reason and still detect the value mismatch' {
                $resource.Value = 5
                $storedSettings.Web.Retries.Reasons = @(
                    @{
                        Code   = 'Web:Retries:Disabled'
                        Phrase = 'The retry limit is zero.'
                    }
                )

                $current = $resource.Get()

                $current.Reasons | Should-BeCollection -Count 1
                $current.Reasons[0].Code | Should-Be -Expected 'Web:Retries:Disabled'
                $current.Reasons[0].Phrase | Should-Be -Expected 'The retry limit is zero.'
                $resource.Test() | Should-BeFalse
            }
        }

        Context 'When only the optional property differs' {
            It 'Should pass only Hidden to Modify() and leave excluded credentials out of the change' {
                $resource.Value = 0
                $resource.Hidden = $false
                $resource.Credential = [PSCredential]::Empty

                $resource.Set()

                $resource.ModifiedProperties | Should-BeCollection -Count 1
                $resource.ModifiedProperties[0] | Should-Be -Expected 'Hidden'
                $storedSettings.Web.Retries.Hidden | Should-BeFalse
                $storedSettings.Web.Retries.Enabled | Should-BeTrue
                $storedSettings.Web.Retries.Value | Should-Be -Expected 0
                $resource.Test() | Should-BeTrue
            }
        }

        Context 'When zero and true replace a nonzero value and false' {
            It 'Should apply only the two differences and keep the matching optional value' {
                $resource.Group = 'Mail'
                $resource.Value = 0
                $resource.Enabled = $true
                $resource.Hidden = $false

                $resource.Set()

                $resource.ModifiedProperties | Should-BeCollection -Count 2
                $resource.ModifiedProperties | Should-ContainCollection -Expected @('Value', 'Enabled') -IgnoreOrder
                $storedSettings.Mail.Retries.Value | Should-Be -Expected 0
                $storedSettings.Mail.Retries.Enabled | Should-BeTrue
                $storedSettings.Mail.Retries.Hidden | Should-BeFalse
                $resource.Test() | Should-BeTrue
            }
        }

        Context 'When another caller introduces drift after Test()' {
            It 'Should read the setting again and repair the new difference' {
                $resource.Value = 0
                $resource.Test() | Should-BeTrue

                $storedSettings.Web.Retries.Value = 3
                $resource.Set()

                $storedSettings.Web.Retries.Value | Should-Be -Expected 0
                $resource.WriteCount | Should-Be -Expected 1
            }
        }

        Context 'When another caller applies the desired value after Test()' {
            It 'Should skip the write even though the previous test detected a difference' {
                $resource.Value = 7
                $resource.Test() | Should-BeFalse
                $storedSettings.Web.Retries.Value = 7
                $resource.Set()

                $resource.WriteCount | Should-Be -Expected 0
                $resource.Test() | Should-BeTrue
            }
        }

        BeforeDiscovery {
            $creationCases = @(
                @{
                    TargetGroup   = 'web'
                    ExpectedGroup = 'Web'
                }
                @{
                    TargetGroup   = 'Worker'
                    ExpectedGroup = 'Worker'
                }
            )
        }

        Context 'When the requested setting is missing' {
            It 'Should create <TargetGroup>/Delay only once with the default Ensure' -ForEach $creationCases {
                $resource.Group = $TargetGroup
                $resource.Name = 'Delay'
                $resource.Value = 10

                $missing = $resource.Get()

                $missing.Group | Should-BeString -CaseSensitive -Expected $ExpectedGroup
                $missing.Name | Should-BeString -CaseSensitive -Expected 'Delay'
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

    Context 'When a profile has neither Ensure nor Reasons' {
        BeforeAll {
            $profilePath = "$PSScriptRoot/Fixtures/ExampleProfile/ExampleProfile.psm1"
            $profileModule = Import-Module -Name $profilePath -PassThru -ErrorAction 'Stop'
            $profileType = & $profileModule { [ExampleProfile] }
        }

        AfterAll {
            $profileModule | Remove-Module -Force -ErrorAction 'Stop'
        }

        BeforeEach {
            $storedProfile = @{
                Label = 'Public'
                Tags  = [System.String[]] @('Blue', 'Green')
            }

            $profile = $profileType::new()
            $profile.Name = 'Web'
            $profile.StoredProfile = $storedProfile
        }

        Context 'When the normalized label already matches' {
            It 'Should return the stored label and skip the write without changing the input' {
                $profile.Label = '  Public  '

                $current = $profile.Get()

                $current.Name | Should-Be -Expected 'Web'
                $current.Label | Should-Be -Expected 'Public'
                $profile.Test() | Should-BeTrue
                $profile.Set()
                $profile.WriteCount | Should-Be -Expected 0
                $profile.Label | Should-Be -Expected '  Public  '
            }
        }

        Context 'When a normalized label differs' {
            It 'Should store the normalized value and leave the omitted properties alone' {
                $profile.Label = '  Private  '

                $profile.Set()

                $storedProfile.Label | Should-Be -Expected 'Private'
                $storedProfile.Tags | Should-ContainCollection -Expected @('Blue', 'Green')
                $profile.Test() | Should-BeTrue
            }
        }

        Context 'When an omitted label is later set to an empty string' {
            It 'Should preserve the existing label until the caller explicitly clears it' {
                $profile.Set()

                $storedProfile.Label | Should-Be -Expected 'Public'
                $profile.WriteCount | Should-Be -Expected 0

                $profile.Label = ''
                $profile.Set()

                $storedProfile.Label | Should-BeString -Expected ''
                $profile.WriteCount | Should-Be -Expected 1
                $profile.Test() | Should-BeTrue
            }
        }

        Context 'When a string array is reordered and then cleared' {
            It 'Should ignore order but enforce an explicitly empty array' {
                $profile.Tags = @('Green', 'Blue')

                $profile.Test() | Should-BeTrue
                $profile.Set()
                $profile.WriteCount | Should-Be -Expected 0

                $profile.Tags = @()
                $profile.Test() | Should-BeFalse
                $profile.Set()

                Should-HaveType -Actual $storedProfile.Tags -Expected ([System.String[]])
                $storedProfile.Tags.Length | Should-Be -Expected 0
                $profile.Test() | Should-BeTrue
            }
        }

        Context 'When an optional enum has no default' {
            It 'Should ignore the unset enum and enforce an explicit member' {
                $modeType = & $profileModule { [ExampleMode] }
                $storedProfile.Mode = $modeType::Manual

                $profile.Test() | Should-BeTrue
                $profile.Set()
                $profile.WriteCount | Should-Be -Expected 0
                $storedProfile.Mode | Should-Be -Expected $modeType::Manual

                $profile.Mode = 'Automatic'
                $profile.Test() | Should-BeFalse
                $profile.Set()

                $storedProfile.Mode | Should-Be -Expected $modeType::Automatic
                $profile.Test() | Should-BeTrue
            }
        }

        Context 'When the primary endpoint and one replica have different ports' {
            It 'Should compare embedded instances by value and return typed instances after Set()' {
                $storedProfile.Primary = @{
                    Name = 'Main'
                    Port = 80
                }
                $storedProfile.Replicas = [System.Collections.Hashtable[]] @(
                    @{
                        Name = 'East'
                        Port = 80
                    }
                    @{
                        Name = 'West'
                        Port = 443
                    }
                )
                $profile.Primary = @{
                    Name = 'Main'
                    Port = 443
                }
                $profile.Replicas = @(
                    @{
                        Name = 'East'
                        Port = 443
                    }
                    @{
                        Name = 'West'
                        Port = 443
                    }
                )

                $profile.Test() | Should-BeFalse
                $profile.Set()

                $current = $profile.Get()
                $endpointType = & $profileModule { [ExampleEndpoint] }
                Should-HaveType -Actual $current.Primary -Expected $endpointType
                Should-HaveType -Actual $current.Replicas -Expected $endpointType.MakeArrayType()
                $current.Primary.Port | Should-Be -Expected 443
                $current.Replicas | Should-BeCollection -Count 2
                $current.Replicas | Should-Any { $_.Name -eq 'East' -and $_.Port -eq 443 }
                $current.Replicas | Should-Any { $_.Name -eq 'West' -and $_.Port -eq 443 }
                $profile.Test() | Should-BeTrue

                $profile.Set()
                $profile.WriteCount | Should-Be -Expected 1
            }
        }

        BeforeDiscovery {
            $operations = @(
                @{ Operation = 'Get' }
                @{ Operation = 'Test' }
                @{ Operation = 'Set' }
            )
        }

        Context 'When the profile name is blank' {
            It 'Should stop <Operation>() before reading or writing' -ForEach $operations {
                $profile.Name = ' '
                $profile.Label = 'Private'

                $failure = { $profile.$Operation() } | Should-Throw

                $failure.Exception.GetBaseException() | Should-HaveType -Expected ([System.ArgumentException])
                $profile.ReadCount | Should-Be -Expected 0
                $profile.WriteCount | Should-Be -Expected 0
                $storedProfile.Label | Should-Be -Expected 'Public'
            }
        }

        Context 'When the profile store is unavailable' {
            It 'Should propagate the read failure from <Operation>() and skip the write' -ForEach $operations {
                $profile.StoredProfile = $null
                $profile.Label = 'Private'

                $failure = { $profile.$Operation() } | Should-Throw

                $failure.Exception.GetBaseException() | Should-HaveType -Expected ([System.IO.IOException])
                $profile.ReadCount | Should-Be -Expected 1
                $profile.WriteCount | Should-Be -Expected 0
            }
        }

        Context 'When the profile is locked against changes' {
            It 'Should propagate the write failure from Set() and leave the profile unchanged' {
                $storedProfile.Locked = $true
                $profile.Label = 'Private'

                $failure = { $profile.Set() } | Should-Throw

                $failure.Exception.GetBaseException() | Should-HaveType -Expected ([System.UnauthorizedAccessException])
                $profile.ReadCount | Should-Be -Expected 1
                $profile.WriteCount | Should-Be -Expected 1
                $storedProfile.Label | Should-Be -Expected 'Public'
                $profile.Test() | Should-BeFalse
            }
        }
    }

    Context 'When a resource declares _exist' {
        BeforeAll {
            $filePath = "$PSScriptRoot/Fixtures/ExampleFile/ExampleFile.psm1"
            $fileModule = Import-Module -Name $filePath -PassThru -ErrorAction 'Stop'
            $fileType = & $fileModule { [ExampleFile] }
        }

        AfterAll {
            $fileModule | Remove-Module -Force -ErrorAction 'Stop'
        }

        BeforeEach {
            $targetPath = Join-Path -Path $TestDrive -ChildPath 'Example.txt'
            Remove-Item -Path $targetPath -ErrorAction 'Ignore'

            $file = $fileType::new()
            $file.Path = $targetPath
        }

        Context 'When the file is missing' {
            It 'Should create the file with the default _exist' {
                $file.Content = 'Hello'

                $file.Get()._exist | Should-BeFalse
                $file.Test() | Should-BeFalse

                $file.Set()

                Get-Content -Path $targetPath -Raw | Should-Be -Expected 'Hello'
                $file.Get()._exist | Should-BeTrue
                $file.Test() | Should-BeTrue
            }

            It 'Should already be in the desired state if _exist is false' {
                $file._exist = $false

                $file.Test() | Should-BeTrue
                $file.Set()

                Test-Path -Path $targetPath | Should-BeFalse
            }
        }

        Context 'When the file exists' {
            BeforeEach {
                Set-Content -Path $targetPath -Value 'Hello' -NoNewline
            }

            It 'Should update only the content if _exist is true' {
                $file.Content = 'Updated'

                $file.Test() | Should-BeFalse
                $file.Set()

                Get-Content -Path $targetPath -Raw | Should-Be -Expected 'Updated'
                $file.Test() | Should-BeTrue
            }

            It 'Should remove the file if _exist is false' {
                $file._exist = $false
                $file.Content = 'Ignored'

                $file.Get()._exist | Should-BeTrue
                $file.Test() | Should-BeFalse

                $file.Set()

                Test-Path -Path $targetPath | Should-BeFalse
                $file.Get()._exist | Should-BeFalse
                $file.Test() | Should-BeTrue
            }
        }

        Context 'When calling the static Set() methods' {
            It 'Should predict a new file for what-if without creating it' {
                $file.Content = 'Hello'

                $result = $fileType::Set($file, $true)

                $result.Item1._exist | Should-BeTrue
                $result.Item1.Content | Should-Be -Expected 'Hello'
                $result.Item2 | Should-BeCollection -Expected @('_exist', 'Content')
                Test-Path -Path $targetPath | Should-BeFalse
            }

            It 'Should report the same result for what-if as for the change' {
                Set-Content -Path $targetPath -Value 'Hello' -NoNewline
                $file.Content = 'Updated'

                $predicted = $fileType::Set($file, $true)

                Get-Content -Path $targetPath -Raw | Should-Be -Expected 'Hello'

                $actual = $fileType::Set($file)

                Get-Content -Path $targetPath -Raw | Should-Be -Expected 'Updated'
                $predicted.Item2 | Should-BeCollection -Expected @('Content')
                $actual.Item2 | Should-BeCollection -Expected @('Content')

                foreach ($name in @('Path', 'Content', '_exist'))
                {
                    $predicted.Item1.$name | Should-Be -Expected $actual.Item1.$name
                }

                $fileType::Set($file).Item2.Count | Should-Be -Expected 0
            }

            It 'Should predict only the key and _exist for a file that what-if would remove' {
                Set-Content -Path $targetPath -Value 'Hello' -NoNewline
                $file._exist = $false

                $predicted = $fileType::Set($file, $true)

                Test-Path -Path $targetPath | Should-BeTrue
                $predicted.Item1.Path | Should-Be -Expected $targetPath
                $predicted.Item1.Content | Should-BeNull
                $predicted.Item1._exist | Should-BeFalse
                $predicted.Item2 | Should-BeCollection -Expected @('_exist')

                $actual = $fileType::Set($file)

                Test-Path -Path $targetPath | Should-BeFalse
                $actual.Item1.Content | Should-BeNull
                $actual.Item1._exist | Should-BeFalse
                $actual.Item2 | Should-BeCollection -Expected @('_exist')
            }
        }
    }

    Context 'When a resource declares _purge' {
        BeforeAll {
            $groupPath = "$PSScriptRoot/Fixtures/ExampleGroup/ExampleGroup.psm1"
            $groupModule = Import-Module -Name $groupPath -PassThru -ErrorAction 'Stop'
            $groupType = & $groupModule { [ExampleGroup] }
        }

        AfterAll {
            $groupModule | Remove-Module -Force -ErrorAction 'Stop'
        }

        BeforeEach {
            $targetPath = Join-Path -Path $TestDrive -ChildPath 'ExampleGroup.txt'
            Set-Content -Path $targetPath -Value @('alice', 'bob', 'mallory')

            $group = $groupType::new()
            $group.Path = $targetPath
        }

        Context 'When the configuration omits _purge' {
            It 'Should ignore a member that the configuration does not list' {
                $group.Members = @('bob', 'alice')

                $group.Test() | Should-BeTrue
                $group.Set()

                $group.WriteCount | Should-Be -Expected 0
                Get-Content -Path $targetPath | Should-BeCollection -Expected @('alice', 'bob', 'mallory')
            }

            It 'Should add a missing member and keep the others' {
                $group.Members = @('alice', 'carol')

                $group.Test() | Should-BeFalse
                $group.Set()
                $group.Set()

                $group.WriteCount | Should-Be -Expected 1
                Get-Content -Path $targetPath | Should-BeCollection -Expected @('alice', 'bob', 'mallory', 'carol')
                $group.Get().Members | Should-BeCollection -Expected @('alice', 'bob', 'mallory', 'carol')
                $group.Test() | Should-BeTrue
            }
        }

        Context 'When the configuration sets _purge to true' {
            BeforeEach {
                $group._purge = $true
            }

            It 'Should remove the members that the configuration does not list' {
                $group.Members = @('carol', 'alice')

                $group.Test() | Should-BeFalse
                $group.Set()
                $group.Set()

                $group.WriteCount | Should-Be -Expected 1
                Get-Content -Path $targetPath | Should-BeCollection -Expected @('alice', 'carol')
                $group.Test() | Should-BeTrue
            }

            It 'Should remove every member for an empty list' {
                $group.Members = @()

                $group.Set()

                Get-Content -Path $targetPath | Should-BeCollection -Count 0
                $group.Test() | Should-BeTrue
            }

            It 'Should not return _purge from Get()' {
                $group.Members = @('alice')

                Should-BeNull -Actual $group.Get()._purge
            }
        }

        Context 'When the list holds objects of a class' {
            BeforeAll {
                $permissionType = & $groupModule { [ExampleGroupPermission] }

                function New-Permission
                {
                    param
                    (
                        [Parameter(Mandatory = $true)]
                        [System.String[]]
                        $Value
                    )

                    foreach ($item in $Value)
                    {
                        $name, $access = $item -split '=', 2

                        @{
                            Name   = $name
                            Access = $access
                        } -as $permissionType
                    }
                }
            }

            BeforeEach {
                $permissionPath = $targetPath + '.permissions'
                Set-Content -Path $permissionPath -Value @('alice=read', 'bob=write', 'mallory=write')
            }

            It 'Should ignore a permission that the configuration does not list' {
                $group.Permissions = New-Permission -Value @('bob=write', 'alice=read')

                $group.Test() | Should-BeTrue
                $group.Set()

                $group.WriteCount | Should-Be -Expected 0
            }

            It 'Should add a missing permission and keep the others' {
                $group.Permissions = New-Permission -Value @('alice=read', 'carol=read')

                $group.Test() | Should-BeFalse
                $group.Set()
                $group.Set()

                $group.WriteCount | Should-Be -Expected 1
                Get-Content -Path $permissionPath |
                    Should-BeCollection -Expected @('alice=read', 'bob=write', 'mallory=write', 'carol=read')
                $group.Test() | Should-BeTrue
            }

            It 'Should remove the permissions that the configuration does not list with a purge' {
                $group._purge = $true
                $group.Permissions = New-Permission -Value @('bob=write', 'alice=read')

                $group.Test() | Should-BeFalse
                $group.Set()
                $group.Set()

                $group.WriteCount | Should-Be -Expected 1
                Get-Content -Path $permissionPath | Should-BeCollection -Expected @('alice=read', 'bob=write')
                $group.Test() | Should-BeTrue
            }

            It 'Should replace a permission that has another access with a purge' {
                $group._purge = $true
                $group.Permissions = New-Permission -Value @('alice=write', 'bob=write', 'mallory=write')

                $group.Set()

                Get-Content -Path $permissionPath |
                    Should-BeCollection -Expected @('bob=write', 'mallory=write', 'alice=write')
                $group.Test() | Should-BeTrue
            }
        }    }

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
