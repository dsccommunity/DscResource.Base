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
                & "$PSScriptRoot/../../../build.ps1" -Tasks 'noop' 3>&1 4>&1 5>&1 6>&1 > $null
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

BeforeAll {
    $script:dscModuleName = 'DscResource.Base'

    Import-Module -Name $script:dscModuleName

    $PSDefaultParameterValues['InModuleScope:ModuleName'] = $script:dscModuleName
    $PSDefaultParameterValues['Mock:ModuleName'] = $script:dscModuleName
    $PSDefaultParameterValues['Should-Invoke:ModuleName'] = $script:dscModuleName
    $PSDefaultParameterValues['Should-NotInvoke:ModuleName'] = $script:dscModuleName
}

AfterAll {
    $PSDefaultParameterValues.Remove('InModuleScope:ModuleName')
    $PSDefaultParameterValues.Remove('Mock:ModuleName')
    $PSDefaultParameterValues.Remove('Should-Invoke:ModuleName')
    $PSDefaultParameterValues.Remove('Should-NotInvoke:ModuleName')

    # Unload the module being tested so that it doesn't impact any other tests.
    Get-Module -Name $script:dscModuleName -All | Remove-Module -Force
}

Describe 'ResourceBase' {
    Context 'When class is instantiated' {
        It 'Should not throw an exception' {
            InModuleScope -ScriptBlock {
                $null = & ({ [ResourceBase]::new() })
            }
        }

        It 'Should have a default or empty constructor' {
            InModuleScope -ScriptBlock {
                $instance = [ResourceBase]::new()
                $instance | Should-NotBeNull
            }
        }

        It 'Should have a constructor that takes one string argument' {
            InModuleScope -ScriptBlock {
                $instance = [ResourceBase]::new($TestDrive)
                $instance | Should-NotBeNull
            }
        }

        It 'Should be the correct type' {
            InModuleScope -ScriptBlock {
                $instance = [ResourceBase]::new()
                Should-HaveType -Actual $instance -Expected ([ResourceBase])
            }
        }
    }
}

Describe 'ResourceBase\ExportInstances()' -Tag 'ExportInstances' {
    It 'Should throw for a resource without an export implementation' {
        InModuleScope -ScriptBlock {
            $mockInstance = [ResourceBase]::new()
            $mockMessage = $mockInstance.localizedData.ExportInstancesMethodNotImplemented -f 'ResourceBase'

            $null = { $mockInstance.ExportInstances($null) } | Should-Throw -ExceptionMessage $mockMessage
        }
    }
}

Describe 'ResourceBase\NewExportInstance()' -Tag 'NewExportInstance' {
    BeforeAll {
        Mock -CommandName Get-ClassName -MockWith {
            @('ResourceBase')
        }

        $mockClass = @'
using module DscResource.Base

class MockExportBase : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Name
}

class MockExportResource : MockExportBase
{
    [DscProperty(Mandatory)]
    [Nullable[System.Boolean]] $Enabled

    [DscProperty(Mandatory)]
    [Nullable[System.Int32]] $Count

    [DscProperty(Mandatory)]
    [Ensure] $Ensure = [Ensure]::Absent

    [DscProperty()]
    [System.String] $Login

    [DscProperty()]
    [PSCredential] $Credential = [PSCredential]::Empty

    [DscProperty()]
    [SecureString] $Token = [SecureString]::new()

    [DscProperty()]
    [PSCredential[]] $Accounts

    [DscProperty()]
    [SecureString[]] $Secrets

    [DscProperty()]
    [System.Collections.Hashtable] $Settings
}

[MockExportResource]::new()
'@

        $mockFilter = InModuleScope -ScriptBlock ([ScriptBlock]::Create($mockClass))
    }

    It 'Should return a new instance of the derived type with inherited keys and explicit false and zero values' {
        $mockFilter.Name = 'Filter'
        $mockFilter.Login = 'FilterLogin'
        $mockFilter.ExcludeDscProperties = @('Name')

        $mockResult = $mockFilter.NewExportInstance(@{
            Name    = 'Current'
            Enabled = $false
            Count   = 0
        })

        Should-HaveType -Actual $mockResult -Expected $mockFilter.GetType()
        $mockResult.Name | Should-BeString -CaseSensitive -Expected 'Current'
        $mockResult.Enabled | Should-BeFalse
        $mockResult.Count | Should-Be -Expected 0
        $mockResult.Login | Should-BeNull
        $mockFilter.Name | Should-BeString -CaseSensitive -Expected 'Filter'
    }

    Context 'When the constructor sets optional credentials' {
        It 'Should clear credential and secure string defaults from the new instance' {
            InModuleScope -Parameters @{
                MockFilter = $mockFilter
            } -ScriptBlock {
                Set-StrictMode -Version 1.0
                $mockResult = $mockFilter.NewExportInstance(@{
                    Name    = 'Current'
                    Enabled = $true
                    Count   = 1
                })

                $mockResult.Credential | Should-BeNull
                $mockResult.Token | Should-BeNull
            }
        }
    }

    Context 'When a credential is mandatory' {
        BeforeAll {
            $mockRequiredClass = @'
using module DscResource.Base

class MockRequiredCredential : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty(Mandatory)]
    [PSCredential] $Credential = [PSCredential]::Empty
}

[MockRequiredCredential]::new()
'@

            $mockRequired = InModuleScope -ScriptBlock ([ScriptBlock]::Create($mockRequiredClass))
        }

        It 'Should reject an export that cannot include the required credential' {
            InModuleScope -Parameters @{
                MockRequired = $mockRequired
            } -ScriptBlock {
                $mockMessage = $mockRequired.localizedData.New_ExportInstance_MissingProperty -f
                    'Credential', 'MockRequiredCredential'

                Set-StrictMode -Version 1.0
                $null = {
                    $mockRequired.NewExportInstance(@{
                        Name = 'Current'
                    })
                } | Should-Throw -ExceptionMessage $mockMessage
            }
        }

        It 'Should identify the missing key and credential together' {
            InModuleScope -Parameters @{
                MockRequired = $mockRequired
            } -ScriptBlock {
                $mockMessage = $mockRequired.localizedData.New_ExportInstance_MissingProperty -f
                    'Credential, Name', 'MockRequiredCredential'

                Set-StrictMode -Version 1.0
                $null = { $mockRequired.NewExportInstance(@{}) } | Should-Throw -ExceptionMessage $mockMessage
            }
        }
    }

    Context 'When mandatory sensitive properties allow null' {
        BeforeDiscovery {
            $mockInputs = @(
                @{ MockProperty = 'Account' }
                @{ MockProperty = 'Token' }
                @{ MockProperty = 'Accounts' }
                @{ MockProperty = 'Tokens' }
                @{ MockProperty = 'CredentialList' }
                @{ MockProperty = 'SecretMap' }
                @{ MockProperty = 'EmptyAccount' }
            )
        }

        BeforeAll {
            $mockNullableClass = @'
using module DscResource.Base

class MockAccountBase : ResourceBase
{
    [DscProperty(Mandatory)]
    [AllowNull()]
    [PSCredential] $Account = [PSCredential]::Empty
}

class MockNullableSecrets : MockAccountBase
{
    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty(Mandatory)]
    [AllowNull()]
    [SecureString] $Token = [SecureString]::new()

    [DscProperty(Mandatory)]
    [AllowNull()]
    [PSCredential[]] $Accounts = @([PSCredential]::Empty)

    [DscProperty(Mandatory)]
    [AllowNull()]
    [SecureString[]] $Tokens = @([SecureString]::new())

    [DscProperty(Mandatory)]
    [AllowNull()]
    [System.Collections.Generic.List[PSCredential]] $CredentialList = @([PSCredential]::Empty)

    [DscProperty(Mandatory)]
    [AllowNull()]
    [System.Collections.Generic.Dictionary[System.String, SecureString]] $SecretMap = @{}

    [DscProperty(Mandatory)]
    [AllowNull()]
    [PSCredential] $EmptyAccount

    MockNullableSecrets()
    {
        $this.SecretMap.Add('Token', [SecureString]::new())
    }
}

[MockNullableSecrets]::new()
'@

            $mockNullable = InModuleScope -ScriptBlock ([ScriptBlock]::Create($mockNullableClass))
        }

        It 'Should clear inherited, scalar and collection defaults and leave unset properties null' {
            InModuleScope -Parameters @{
                MockNullable = $mockNullable
            } -ScriptBlock {
                Set-StrictMode -Version 1.0
                $mockResult = $mockNullable.NewExportInstance(@{ Name = 'Nightly' })

                $mockResult.Name | Should-Be 'Nightly'
                Should-BeNull -Actual $mockResult.Account
                Should-BeNull -Actual $mockResult.Token
                Should-BeNull -Actual $mockResult.Accounts
                Should-BeNull -Actual $mockResult.Tokens
                Should-BeNull -Actual $mockResult.CredentialList
                Should-BeNull -Actual $mockResult.SecretMap
                Should-BeNull -Actual $mockResult.EmptyAccount
            }
        }

        It 'Should reject an entry for <MockProperty> even if the property allows null' -ForEach $mockInputs {
            InModuleScope -Parameters @{
                MockNullable = $mockNullable
                MockProperty = $mockProperty
            } -ScriptBlock {
                $mockProperties = @{
                    Name          = 'Nightly'
                    $mockProperty = $mockNullable.$mockProperty
                }
                $mockMessage = $mockNullable.localizedData.InvalidExportProperty -f $mockProperty, 'MockNullableSecrets'

                Set-StrictMode -Version 1.0
                $null = { $mockNullable.NewExportInstance($mockProperties) } |
                    Should-Throw -AllowNonTerminatingError -ExceptionMessage $mockMessage
            }
        }
    }

    Context 'When only some mandatory properties can be empty in an export' {
        BeforeAll {
            $mockMixedClass = @'
using module DscResource.Base

class MockMixedRequirements : ResourceBase
{
    [DscProperty(Key)]
    [AllowNull()]
    [PSCredential] $Identity

    [DscProperty(Mandatory)]
    [AllowNull()]
    [System.String] $Destination

    [DscProperty(Mandatory)]
    [AllowNull()]
    [PSCredential] $Account

    [DscProperty(Mandatory)]
    [SecureString] $Token

    [DscProperty(Mandatory)]
    [PSCredential[]] $Accounts
}

[MockMixedRequirements]::new()
'@

            $mockMixed = InModuleScope -ScriptBlock ([ScriptBlock]::Create($mockMixedClass))
        }

        It 'Should still report the sensitive key, missing setting and secrets without AllowNull' {
            InModuleScope -Parameters @{
                MockMixed = $mockMixed
            } -ScriptBlock {
                $mockMessage = $mockMixed.localizedData.New_ExportInstance_MissingProperty -f
                    'Accounts, Destination, Identity, Token', 'MockMixedRequirements'

                Set-StrictMode -Version 1.0
                $null = { $mockMixed.NewExportInstance(@{ Destination = $null }) } |
                    Should-Throw -AllowNonTerminatingError -ExceptionMessage $mockMessage
            }
        }
    }

    Context 'When the resource has optional credential collections' {
        BeforeDiscovery {
            $mockPopulatedLists = @(
                @{
                    MockProperty   = 'Accounts'
                    MockList       = 'Credentials'
                    MockMessageKey = 'InvalidExportProperty'
                }
                @{
                    MockProperty   = 'Tokens'
                    MockList       = 'SecureStrings'
                    MockMessageKey = 'InvalidExportProperty'
                }
                @{
                    MockProperty   = 'Items'
                    MockList       = 'ObjectsWithCredential'
                    MockMessageKey = 'SensitiveExportValue'
                }
                @{
                    MockProperty   = 'Items'
                    MockList       = 'ObjectsWithSecureString'
                    MockMessageKey = 'SensitiveExportValue'
                }
            )
        }

        BeforeAll {
            $mockUserName = [System.Guid]::NewGuid().ToString()
            $mockPassword = [System.Guid]::NewGuid().ToString()
            $mockSecureString = ConvertTo-SecureString -String $mockPassword -AsPlainText -Force
            $mockCredential = [PSCredential]::new($mockUserName, $mockSecureString)

            $mockCollectionClass = @'
using module DscResource.Base

class MockExportCollections : ResourceBase
{
    hidden static [PSCredential] $DefaultCredential

    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty()]
    [ValidateNotNull()]
    [PSCredential] $Credential

    [DscProperty()]
    [System.Collections.Generic.List[PSCredential]] $Accounts = @([MockExportCollections]::DefaultCredential)

    [DscProperty()]
    [System.Collections.Generic.List[SecureString]] $Tokens = @([MockExportCollections]::DefaultCredential.Password)

    [DscProperty()]
    [System.Collections.Generic.List[System.Object]] $Items

    [DscProperty()]
    [System.Collections.Generic.Dictionary[System.String, SecureString]] $Secrets = @{}
}

[MockExportCollections]::DefaultCredential = $mockCredential
[MockExportCollections]::new()
'@

            $mockCollections = InModuleScope -Parameters @{
                MockCredential = $mockCredential
            } -ScriptBlock (
                [ScriptBlock]::Create($mockCollectionClass)
            )

            $mockLists = @{
                Credentials             = [System.Collections.Generic.List[PSCredential]] @($mockCredential)
                SecureStrings           = [System.Collections.Generic.List[SecureString]] @($mockSecureString)
                ObjectsWithCredential   = [System.Collections.Generic.List[System.Object]] @('safe', $mockCredential)
                ObjectsWithSecureString = [System.Collections.Generic.List[System.Object]] @('safe', $mockSecureString)
            }
        }

        AfterAll {
            $mockCollections.GetType()::DefaultCredential = $null
            $mockSecureString.Dispose()
        }

        It 'Should leave a null credential unchanged and clear sensitive collections' {
            InModuleScope -Parameters @{
                MockCollections = $mockCollections
                MockUserName    = $mockUserName
                MockPassword    = $mockPassword
            } -ScriptBlock {
                ($mockCollections.Accounts[0].UserName -ceq $mockUserName) | Should-BeTrue
                ($mockCollections.Accounts[0].Password.Length -gt 0) | Should-BeTrue
                ($mockCollections.Tokens[0].Length -gt 0) | Should-BeTrue

                Set-StrictMode -Version 1.0
                $mockResult = $mockCollections.NewExportInstance(@{
                    Name = 'Current'
                })

                ($mockResult.Name -ceq 'Current') | Should-BeTrue
                $mockResult.Credential | Should-BeNull
                Should-BeNull -Actual $mockResult.Accounts
                Should-BeNull -Actual $mockResult.Tokens
                Should-BeNull -Actual $mockResult.Secrets

                $mockJson = ConvertTo-Json -InputObject $mockResult -Depth 6 -Compress
                $mockJson.Contains($mockUserName) | Should-BeFalse
                $mockJson.Contains($mockPassword) | Should-BeFalse
            }
        }

        It 'Should reject <MockList> in <MockProperty> without exposing sensitive data' -ForEach $mockPopulatedLists {
            InModuleScope -Parameters @{
                MockCollections = $mockCollections
                MockProperty    = $mockProperty
                MockValues      = $mockLists[$mockList]
                MockMessageKey  = $mockMessageKey
            } -ScriptBlock {
                $mockProperties = @{
                    Name          = 'Current'
                    $mockProperty = $mockValues
                }
                $mockExpected = $mockCollections.localizedData[$mockMessageKey] -f $mockProperty, 'MockExportCollections'
                $mockOutput = [System.Collections.Generic.List[System.Object]]::new()

                Set-StrictMode -Version 1.0
                $mockError = {
                    $mockCollections.NewExportInstance($mockProperties) |
                        ForEach-Object -Process { $mockOutput.Add($_) }
                } | Should-Throw

                $mockOutput.Count | Should-Be -Expected 0

                # Compare the complete message without printing its contents on failure.
                ($mockError.Exception.Message -ceq $mockExpected) | Should-BeTrue
            }
        }

        It 'Should reject even an empty list declared to hold credentials' {
            InModuleScope -Parameters @{
                MockCollections = $mockCollections
            } -ScriptBlock {
                $mockMessage = $mockCollections.localizedData.InvalidExportProperty -f
                    'Accounts', 'MockExportCollections'
                $mockProperties = @{
                    Name     = 'Current'
                    Accounts = @()
                }

                Set-StrictMode -Version 1.0
                $null = { $mockCollections.NewExportInstance($mockProperties) } | Should-Throw -ExceptionMessage $mockMessage
            }
        }
    }

    Context 'When a DSC property contains a dictionary' {
        BeforeDiscovery {
            $mockSensitiveMaps = @(
                @{
                    MockCase     = 'a credential in a value'
                    MockSettings = @{
                        Values  = 'safe'
                        Account = [PSCredential]::Empty
                    }
                }
                @{
                    MockCase     = 'a secure string in a key'
                    MockSettings = @{
                        ([SecureString]::new()) = 'safe'
                    }
                }
            )
        }

        It 'Should reject <MockCase>' -ForEach $mockSensitiveMaps {
            InModuleScope -Parameters @{
                MockFilter   = $mockFilter
                MockSettings = $mockSettings
            } -ScriptBlock {
                $mockMessage = $mockFilter.localizedData.SensitiveExportValue -f 'Settings', 'MockExportResource'
                $mockProperties = @{
                    Name     = 'Current'
                    Enabled  = $false
                    Count    = 0
                    Settings = $mockSettings
                }

                Set-StrictMode -Version 1.0
                $null = { $mockFilter.NewExportInstance($mockProperties) } | Should-Throw -ExceptionMessage $mockMessage
            }
        }

        It 'Should keep ordinary dictionary values' {
            InModuleScope -Parameters @{
                MockFilter = $mockFilter
            } -ScriptBlock {
                Set-StrictMode -Version 1.0
                $mockResult = $mockFilter.NewExportInstance(@{
                    Name     = 'Current'
                    Enabled  = $false
                    Count    = 0
                    Settings = @{
                        Retries = 0
                    }
                })

                $mockResult.Settings.Retries | Should-Be -Expected 0
            }
        }
    }

    Context 'When a key or mandatory property is missing or null' {
        BeforeDiscovery {
            $mockMissingProperties = @(
                @{
                    MockName       = 'Name'
                    MockProperties = @{
                        Enabled = $false
                        Count   = 0
                    }
                }
                @{
                    MockName       = 'Enabled'
                    MockProperties = @{
                        Name  = 'Current'
                        Count = 0
                    }
                }
                @{
                    MockName       = 'Count'
                    MockProperties = @{
                        Name    = 'Current'
                        Enabled = $false
                        Count   = $null
                    }
                }
            )
        }

        It 'Should identify the missing property <MockName>' -ForEach $mockMissingProperties {
            InModuleScope -Parameters @{
                MockFilter     = $mockFilter
                MockName       = $MockName
                MockProperties = $MockProperties
            } -ScriptBlock {
                $mockMessage = $mockFilter.localizedData.New_ExportInstance_MissingProperty -f $MockName, 'MockExportResource'

                Set-StrictMode -Version 1.0
                $null = { $mockFilter.NewExportInstance($MockProperties) } |
                    Should-Throw -ExceptionMessage $mockMessage
            }
        }
    }

    Context 'When the resource declares Ensure' {
        It 'Should report an existing instance as present by default' {
            InModuleScope -Parameters @{
                MockFilter = $mockFilter
            } -ScriptBlock {
                Set-StrictMode -Version 1.0
                $mockResult = $mockFilter.NewExportInstance(@{
                    Name    = 'Current'
                    Enabled = $false
                    Count   = 0
                })

                $mockResult.Ensure | Should-Be -Expected ([Ensure]::Present)
            }
        }

        It 'Should preserve an explicit state' {
            InModuleScope -Parameters @{
                MockFilter = $mockFilter
            } -ScriptBlock {
                Set-StrictMode -Version 1.0
                $mockResult = $mockFilter.NewExportInstance(@{
                    Name    = 'Current'
                    Enabled = $false
                    Count   = 0
                    Ensure  = 'Absent'
                })

                $mockResult.Ensure | Should-Be -Expected ([Ensure]::Absent)
            }
        }
    }

    Context 'When the resource declares _exist' {
        BeforeAll {
            # The default differs from the expected export value.
            $mockExistClass = @'
using module DscResource.Base

class MockExistResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty()]
    [System.Boolean] $_exist = $false
}

[MockExistResource]::new()
'@

            $mockExist = InModuleScope -ScriptBlock ([ScriptBlock]::Create($mockExistClass))
        }

        It 'Should report an existing instance by default' {
            InModuleScope -Parameters @{
                MockExist = $mockExist
            } -ScriptBlock {
                Set-StrictMode -Version 1.0
                $mockResult = $mockExist.NewExportInstance(@{
                    Name = 'Current'
                })

                $mockResult._exist | Should-BeTrue
            }
        }

        It 'Should preserve an explicit state' {
            InModuleScope -Parameters @{
                MockExist = $mockExist
            } -ScriptBlock {
                Set-StrictMode -Version 1.0
                $mockResult = $mockExist.NewExportInstance(@{
                    Name   = 'Current'
                    _exist = $false
                })

                $mockResult._exist | Should-BeFalse
            }
        }
    }

    Context 'When the resource uses a different numeric value for Present' {
        BeforeAll {
            $mockAlternateClass = @'
using module DscResource.Base

enum MockEnsure
{
    Present = 0
    Absent = 1
}

class MockAlternateResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty(Mandatory)]
    [MockEnsure] $Ensure = [MockEnsure]::Absent
}

[MockAlternateResource]::new()
'@

            $mockAlternate = InModuleScope -ScriptBlock ([ScriptBlock]::Create($mockAlternateClass))
        }

        It 'Should select Present by name if Ensure is omitted' {
            InModuleScope -Parameters @{
                MockAlternate = $mockAlternate
            } -ScriptBlock {
                Set-StrictMode -Version 1.0
                $mockResult = $mockAlternate.NewExportInstance(@{
                    Name = 'Current'
                })

                $mockResult.Ensure.ToString() | Should-BeString -CaseSensitive -Expected 'Present'
            }
        }
    }

    Context 'When a constructor supplies a sensitive value in an object property' {
        BeforeAll {
            $mockDefaultClass = @'
using module DscResource.Base

class MockExportDefaults : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty()]
    [System.Object[]] $Metadata = @('first', [PSCredential]::Empty)
}

[MockExportDefaults]::new()
'@

            $mockDefaults = InModuleScope -ScriptBlock ([ScriptBlock]::Create($mockDefaultClass))
        }

        It 'Should reject a credential in the default array' {
            InModuleScope -Parameters @{
                MockDefaults = $mockDefaults
            } -ScriptBlock {
                $mockMessage = $mockDefaults.localizedData.SensitiveExportValue -f 'Metadata', 'MockExportDefaults'

                Set-StrictMode -Version 1.0
                $null = {
                    $mockDefaults.NewExportInstance(@{
                        Name = 'Current'
                    })
                } | Should-Throw -ExceptionMessage $mockMessage
            }
        }
    }

    It 'Should reject the property <MockName> before converting its value' -ForEach @(
        @{
            MockName = 'Unknown'
        }
        @{
            MockName = 'CachedDesiredState'
        }
        @{
            MockName = 'credential'
        }
        @{
            MockName = 'Token'
        }
        @{
            MockName = 'Accounts'
        }
        @{
            MockName = 'Secrets'
        }
    ) {
        $mockMessage = $mockFilter.localizedData.InvalidExportProperty -f $MockName, 'MockExportResource'

        $null = {
            $mockFilter.NewExportInstance(@{
                $MockName = 'invalid'
            })
        } | Should-Throw -ExceptionMessage $mockMessage
    }

    It 'Should reject a credential passed to a string property' {
        $mockMessage = $mockFilter.localizedData.SensitiveExportValue -f 'Login', 'MockExportResource'

        $null = {
            $mockFilter.NewExportInstance(@{
                Login = [PSCredential]::Empty
            })
        } | Should-Throw -ExceptionMessage $mockMessage
    }

    It 'Should reject a secure string among other values' {
        $mockMessage = $mockFilter.localizedData.SensitiveExportValue -f 'Login', 'MockExportResource'

        $null = {
            $mockFilter.NewExportInstance(@{
                Login = @('first', [SecureString]::new())
            })
        } | Should-Throw -ExceptionMessage $mockMessage
    }
}

Describe 'ResourceBase\GetCurrentState()' -Tag 'GetCurrentState' {
    Context 'When the required methods are not overridden' {
        BeforeAll {
            $mockResourceBaseInstance = InModuleScope -ScriptBlock {
                [ResourceBase]::new()
            }
        }

        Context 'When there is no override for the method GetCurrentState' {
            It 'Should throw the correct error' {
                $null = { $mockResourceBaseInstance.GetCurrentState(@{}) } | Should-Throw -ExceptionMessage $mockResourceBaseInstance.GetCurrentStateMethodNotImplemented
            }
        }
    }
}

Describe 'ResourceBase\Modify()' -Tag 'Modify' {
    Context 'When the required methods are not overridden' {
        BeforeAll {
            $mockResourceBaseInstance = InModuleScope -ScriptBlock {
                [ResourceBase]::new()
            }
        }


        Context 'When there is no override for the method Modify' {
            It 'Should throw the correct error' {
                $null = { $mockResourceBaseInstance.Modify(@{}) } | Should-Throw -ExceptionMessage $mockResourceBaseInstance.ModifyMethodNotImplemented
            }
        }
    }
}

Describe 'ResourceBase\AssertProperties()' -Tag 'AssertProperties' {
    BeforeAll {
        $mockResourceBaseInstance = InModuleScope -ScriptBlock {
            [ResourceBase]::new()
        }
    }

    It 'Should not throw' {
        $mockDesiredState = @{
            MyProperty1 = 'MyValue1'
        }

        $null = & ({ $mockResourceBaseInstance.AssertProperties($mockDesiredState) })
    }
}

Describe 'ResourceBase\NormalizeProperties()' -Tag 'NormalizeProperties' {
    BeforeAll {
        $mockResourceBaseInstance = InModuleScope -ScriptBlock {
            [ResourceBase]::new()
        }
    }

    It 'Should not throw' {
        $mockDesiredState = @{
            MyProperty1 = 'MyValue1'
        }

        $null = & ({ $mockResourceBaseInstance.NormalizeProperties($mockDesiredState) })
    }
}

Describe 'ResourceBase\Assert()' -Tag 'Assert' {
    Context 'When the resource has cached desired properties' {
        BeforeAll {
            $mockInstance = InModuleScope -ScriptBlock {
                [ResourceBase]::new()
            }

            $mockInstance | Add-Member -NotePropertyMembers @{
                MockCalls = [System.Collections.Generic.List[System.Object]]::new()
            }

            $mockInstance | Add-Member -Force -MemberType ScriptMethod -Name 'AssertProperties' -Value {
                $this.MockCalls.Add($args[0])
            }
        }

        It 'Should call AssertProperties() once with the cached desired state' {
            InModuleScope -Parameters @{
                MockInstance = $mockInstance
            } -ScriptBlock {
                $mockDesiredState = @{
                    Name = 'Sample'
                }

                $mockInstance.CachedDesiredState = $mockDesiredState

                Set-StrictMode -Version 1.0
                $mockInstance.Assert()

                $mockInstance.MockCalls.Count | Should-Be -Expected 1
                $mockInstance.MockCalls[0] | Should-BeSame -Expected $mockDesiredState
            }
        }
    }
}

Describe 'ResourceBase\Normalize()' -Tag 'Normalize' {
    Context 'When the resource has cached desired properties' {
        BeforeAll {
            $mockInstance = InModuleScope -ScriptBlock {
                [ResourceBase]::new()
            }

            $mockInstance | Add-Member -NotePropertyMembers @{
                MockCalls = [System.Collections.Generic.List[System.Object]]::new()
            }

            $mockInstance | Add-Member -Force -MemberType ScriptMethod -Name 'NormalizeProperties' -Value {
                $this.MockCalls.Add($args[0])
            }
        }

        It 'Should call NormalizeProperties() once with the cached desired state' {
            InModuleScope -Parameters @{
                MockInstance = $mockInstance
            } -ScriptBlock {
                $mockDesiredState = @{
                    Name = 'Sample'
                }

                $mockInstance.CachedDesiredState = $mockDesiredState

                Set-StrictMode -Version 1.0
                $mockInstance.Normalize()

                $mockInstance.MockCalls.Count | Should-Be -Expected 1
                $mockInstance.MockCalls[0] | Should-BeSame -Expected $mockDesiredState
            }
        }
    }
}

Describe 'ResourceBase\Get()' -Tag 'Get' {
    Context 'When the system is in the desired state' {
        Context 'When the object should be Present' {
            BeforeAll {
                Mock -CommandName Get-ClassName -MockWith {
                    # Only return localized strings for this class name.
                    @('ResourceBase')
                }

                <#
                    Must use a here-string because we need to pass 'using' which must be
                    first in a scriptblock, but if it is outside the here-string then
                    PowerShell will fail to parse the test script.
                #>
                $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [Ensure]
    $Ensure = [Ensure]::Present

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    <#
        This will test so that a key value do not need to be enforced, and still
        be returned by Get().
    #>
    MyMockResource() : base ()
    {
        # These properties will not be enforced.
        $this.ExcludeDscProperties = @(
            'MyResourceKeyProperty1'
        )
    }

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        <#
            This does not return the key property that is not being enforce, to let
            the base class' method Get() return that value.
        #>
        return @{
            MyResourceKeyProperty1 = 'MyValue1'
            MyResourceProperty2 = 'MyValue2'
        }
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

                InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
            }

            It 'Should have correctly instantiated the resource class' {
                InModuleScope -ScriptBlock {
                    Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
                }
            }

            It 'Should return the correct values for the properties' {
                InModuleScope -ScriptBlock {
                    $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'
                    $mockResourceBaseInstance.MyResourceProperty2 = 'MyValue2'

                    $getResult = $mockResourceBaseInstance.Get()

                    $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                    $getResult.MyResourceProperty2 | Should-Be -Expected 'MyValue2'
                    $getResult.Ensure | Should-Be -Expected ([Ensure]::Present)

                    Should-HaveType -Actual $getResult.Reasons -Expected ([System.Collections.Hashtable[]])
                    $getResult.Reasons | Should-BeCollection -Count 0
                }
            }
        }

        Context 'When the object should be Absent' {
            BeforeAll {
                Mock -CommandName Get-ClassName -MockWith {
                    # Only return localized strings for this class name.
                    @('ResourceBase')
                }

                <#
                    Must use a here-string because we need to pass 'using' which must be
                    first in a scriptblock, but if it is outside the here-string then
                    PowerShell will fail to parse the test script.
                #>
                $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [Ensure]
    $Ensure = [Ensure]::Present

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    <#
        Tests to enforce a key property even if we do not return the key property value
        from the method GetCurrentState.
    #>
    MyMockResource() : base ()
    {
        # Test not to add the key property to the list of properties that are not enforced.
        $this.ExcludeDscProperties = @('MyResourceKeyProperty1')
    }

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return @{
            MyResourceProperty2 = $null
        }
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

                InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
            }

            It 'Should have correctly instantiated the resource class' {
                InModuleScope -ScriptBlock {
                    Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
                }
            }

            It 'Should return the correct values for the properties' {
                InModuleScope -ScriptBlock {
                    $mockResourceBaseInstance.Ensure = [Ensure]::Absent
                    $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'

                    $getResult = $mockResourceBaseInstance.Get()

                    $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                    $getResult.MyResourceProperty2 | Should-BeNull
                    $getResult.Ensure | Should-Be -Expected ([Ensure]::Absent)

                    Should-HaveType -Actual $getResult.Reasons -Expected ([System.Collections.Hashtable[]])
                    $getResult.Reasons | Should-BeCollection -Count 0
                }
            }
        }

        Context 'When returning Ensure property from method GetCurrentState()' {
            Context 'When the configuration should be present' {
                BeforeAll {
                    Mock -CommandName Get-ClassName -MockWith {
                        # Only return localized strings for this class name.
                        @('ResourceBase')
                    }

                    <#
                        Must use a here-string because we need to pass 'using' which must be
                        first in a scriptblock, but if it is outside the here-string then
                        PowerShell will fail to parse the test script.
                    #>
                    $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [Ensure]
    $Ensure = [Ensure]::Present

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return @{
            Ensure = [Ensure]::Present
            MyResourceKeyProperty1 = 'MyValue1'
            MyResourceProperty2 = 'MyValue2'
        }
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

                    InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
                }

                It 'Should have correctly instantiated the resource class' {
                    InModuleScope -ScriptBlock {
                        Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
                    }
                }

                It 'Should return the correct values for the properties' {
                    InModuleScope -ScriptBlock {
                        $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'
                        $mockResourceBaseInstance.MyResourceProperty2 = 'MyValue2'

                        $getResult = $mockResourceBaseInstance.Get()

                        $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                        $getResult.MyResourceProperty2 | Should-Be -Expected 'MyValue2'
                        $getResult.Ensure | Should-Be -Expected ([Ensure]::Present)

                        Should-HaveType -Actual $getResult.Reasons -Expected ([System.Collections.Hashtable[]])
                        $getResult.Reasons | Should-BeCollection -Count 0
                    }
                }
            }

            Context 'When the configuration should be absent' {
                BeforeAll {
                    Mock -CommandName Get-ClassName -MockWith {
                        # Only return localized strings for this class name.
                        @('ResourceBase')
                    }

                    <#
                        Must use a here-string because we need to pass 'using' which must be
                        first in a scriptblock, but if it is outside the here-string then
                        PowerShell will fail to parse the test script.
                    #>
                    $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [Ensure]
    $Ensure = [Ensure]::Present

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return @{
            Ensure = [Ensure]::Absent
            MyResourceKeyProperty1 = 'MyValue1'
            MyResourceProperty2 = $null
        }
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

                    InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
                }

                It 'Should have correctly instantiated the resource class' {
                    InModuleScope -ScriptBlock {
                        Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
                    }
                }

                It 'Should return the correct values for the properties' {
                    InModuleScope -ScriptBlock {
                        $mockResourceBaseInstance.Ensure = [Ensure]::Absent
                        $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'

                        $getResult = $mockResourceBaseInstance.Get()

                        $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                        $getResult.MyResourceProperty2 | Should-BeNull
                        $getResult.Ensure | Should-Be -Expected ([Ensure]::Absent)

                        Should-HaveType -Actual $getResult.Reasons -Expected ([System.Collections.Hashtable[]])
                        $getResult.Reasons | Should-BeCollection -Count 0
                    }
                }
            }
        }
    }

    Context 'When the system is not in the desired state' {
        BeforeAll {
            Mock -CommandName Get-ClassName -MockWith {
                # Only return localized strings for this class name.
                @('ResourceBase')
            }
        }

        Context 'When the configuration should be present' {
            Context 'When a non-mandatory parameter is not in desired state' {
                BeforeAll {
                    <#
                        Must use a here-string because we need to pass 'using' which must be
                        first in a scriptblock, but if it is outside the here-string then
                        PowerShell will fail to parse the test script.
                    #>
                    $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [Ensure]
    $Ensure = [Ensure]::Present

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    MyMockResource() : base ()
    {
        # Test not to add the key property to the list of properties that are not enforced.
        $this.ExcludeDscProperties = @('MyResourceKeyProperty1')
    }

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return @{
            MyResourceKeyProperty1 = 'MyValue1'
            MyResourceProperty2 = 'MyValue2'
        }
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

                    InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
                }

                It 'Should have correctly instantiated the resource class' {
                    InModuleScope -ScriptBlock {
                        Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
                    }
                }

                It 'Should return the correct values for the properties' {
                    InModuleScope -ScriptBlock {
                        $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'
                        $mockResourceBaseInstance.MyResourceProperty2 = 'NewValue2'

                        $getResult = $mockResourceBaseInstance.Get()

                        $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                        $getResult.MyResourceProperty2 | Should-Be -Expected 'MyValue2'
                        $getResult.Ensure | Should-Be -Expected ([Ensure]::Present)

                        Should-HaveType -Actual $getResult.Reasons -Expected ([System.Collections.Hashtable[]])

                        $getResult.Reasons | Should-BeCollection -Count 1
                        $getResult.Reasons[0].Code | Should-Be -Expected 'MyMockResource:MyMockResource:MyResourceProperty2'
                        $getResult.Reasons[0].Phrase | Should-Be -Expected 'The property MyResourceProperty2 should be "NewValue2", but was "MyValue2"'
                    }
                }
            }

            Context 'When the object should be Present' {
                BeforeAll {
                    <#
                        Must use a here-string because we need to pass 'using' which must be
                        first in a scriptblock, but if it is outside the here-string then
                        PowerShell will fail to parse the test script.
                    #>
                    $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [Ensure]
    $Ensure = [Ensure]::Present

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    MyMockResource() : base ()
    {
        # Test not to add the key property to the list of properties that are not enforced.
        $this.ExcludeDscProperties = @('MyResourceKeyProperty1')
    }

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return @{
        }
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

                    InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
                }

                It 'Should have correctly instantiated the resource class' {
                    InModuleScope -ScriptBlock {
                        Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
                    }
                }

                It 'Should return the correct values for the properties' {
                    InModuleScope -ScriptBlock {
                        $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'

                        $getResult = $mockResourceBaseInstance.Get()

                        $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                        $getResult.Ensure | Should-Be -Expected ([Ensure]::Absent)

                        Should-HaveType -Actual $getResult.Reasons -Expected ([System.Collections.Hashtable[]])

                        $getResult.Reasons | Should-BeCollection -Count 1
                        $getResult.Reasons[0].Code | Should-Be -Expected 'MyMockResource:MyMockResource:Ensure'
                        $getResult.Reasons[0].Phrase | Should-Be -Expected 'The property Ensure should be "Present", but was "Absent"'
                    }
                }
            }
        }

        Context 'When the object should be Absent' {
            BeforeAll {
                Mock -CommandName Get-ClassName -MockWith {
                    # Only return localized strings for this class name.
                    @('ResourceBase')
                }

                <#
                    Must use a here-string because we need to pass 'using' which must be
                    first in a scriptblock, but if it is outside the here-string then
                    PowerShell will fail to parse the test script.
                #>
                $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [Ensure]
    $Ensure = [Ensure]::Present

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    MyMockResource() : base ()
    {
        # Test not to add the key property to the list of properties that are not enforced.
        $this.ExcludeDscProperties = @('MyResourceKeyProperty1')
    }

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return @{
            MyResourceKeyProperty1 = 'MyValue1'
            MyResourceProperty2 = 'MyValue2'
        }
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

                InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
            }

            It 'Should have correctly instantiated the resource class' {
                InModuleScope -ScriptBlock {
                    Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
                }
            }

            It 'Should return the correct values for the properties' {
                InModuleScope -ScriptBlock {
                    $mockResourceBaseInstance.Ensure = [Ensure]::Absent
                    $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'

                    $getResult = $mockResourceBaseInstance.Get()

                    $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                    $getResult.MyResourceProperty2 | Should-Be -Expected 'MyValue2'
                    $getResult.Ensure | Should-Be -Expected ([Ensure]::Present)

                    Should-HaveType -Actual $getResult.Reasons -Expected ([System.Collections.Hashtable[]])

                    $getResult.Reasons | Should-BeCollection -Count 1
                    $getResult.Reasons[0].Code | Should-Be -Expected 'MyMockResource:MyMockResource:Ensure'
                    $getResult.Reasons[0].Phrase | Should-Be -Expected 'The property Ensure should be "Absent", but was "Present"'
                }
            }
        }

        Context 'When returning Ensure property from method GetCurrentState()' {
            Context 'When the configuration should be present' {
                BeforeAll {
                    <#
                        Must use a here-string because we need to pass 'using' which must be
                        first in a scriptblock, but if it is outside the here-string then
                        PowerShell will fail to parse the test script.
                    #>
                    $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [Ensure]
    $Ensure = ([Ensure]::Present)

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return @{
            Ensure = ([Ensure]::Absent)
            MyResourceKeyProperty1 = 'MyValue1'
            MyResourceProperty2 = 'MyValue2'
        }
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

                    InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
                }

                It 'Should have correctly instantiated the resource class' {
                    InModuleScope -ScriptBlock {
                        Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
                    }
                }

                It 'Should return the correct values for the properties' {
                    InModuleScope -ScriptBlock {
                        $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'
                        $mockResourceBaseInstance.MyResourceProperty2 = 'NewValue2'

                        $getResult = $mockResourceBaseInstance.Get()

                        $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                        $getResult.MyResourceProperty2 | Should-Be -Expected 'MyValue2'
                        $getResult.Ensure | Should-Be -Expected ([Ensure]::Absent)

                        Should-HaveType -Actual $getResult.Reasons -Expected ([System.Collections.Hashtable[]])

                        $getResult.Reasons | Should-BeCollection -Count 2

                        # The order in the array was sometimes different so could not use array index ($getResult.Reasons[0]).
                        $getResult.Reasons.Code | Should-ContainCollection -Expected 'MyMockResource:MyMockResource:MyResourceProperty2'
                        $getResult.Reasons.Code | Should-ContainCollection -Expected 'MyMockResource:MyMockResource:Ensure'
                        $getResult.Reasons.Phrase | Should-ContainCollection -Expected 'The property MyResourceProperty2 should be "NewValue2", but was "MyValue2"'
                        $getResult.Reasons.Phrase | Should-ContainCollection -Expected 'The property Ensure should be "Present", but was "Absent"'
                    }
                }
            }

            Context 'When the configuration should be absent' {
                BeforeAll {
                    Mock -CommandName Get-ClassName -MockWith {
                        # Only return localized strings for this class name.
                        @('ResourceBase')
                    }

                    <#
                        Must use a here-string because we need to pass 'using' which must be
                        first in a scriptblock, but if it is outside the here-string then
                        PowerShell will fail to parse the test script.
                    #>
                    $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [Ensure]
    $Ensure = [Ensure]::Present

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return @{
            Ensure = [Ensure]::Present
            MyResourceKeyProperty1 = 'MyValue1'
            MyResourceProperty2 = 'MyValue2'
        }
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

                    InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
                }

                It 'Should have correctly instantiated the resource class' {
                    InModuleScope -ScriptBlock {
                        Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
                    }
                }

                It 'Should return the correct values for the properties' {
                    InModuleScope -ScriptBlock {
                        $mockResourceBaseInstance.Ensure = [Ensure]::Absent
                        $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'

                        $getResult = $mockResourceBaseInstance.Get()

                        $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                        $getResult.MyResourceProperty2 | Should-Be -Expected 'MyValue2'
                        $getResult.Ensure | Should-Be -Expected ([Ensure]::Present)

                        Should-HaveType -Actual $getResult.Reasons -Expected ([System.Collections.Hashtable[]])

                        $getResult.Reasons | Should-BeCollection -Count 1

                        $getResult.Reasons[0].Code | Should-Be -Expected 'MyMockResource:MyMockResource:Ensure'
                        $getResult.Reasons[0].Phrase | Should-Be -Expected 'The property Ensure should be "Absent", but was "Present"'
                    }
                }
            }
        }
    }

    Context 'When the resource declares _exist' {
        BeforeAll {
            Mock -CommandName Get-ClassName -MockWith {
                # Only return localized strings for this class name.
                @('ResourceBase')
            }

            $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.Boolean]
    $_exist = $true

    hidden [System.Collections.Hashtable] $MockCurrentState

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return $this.MockCurrentState.Clone()
    }
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

            InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
        }

        BeforeDiscovery {
            $existCases = @(
                @{
                    Description      = 'the current state includes the key'
                    MockCurrentState  = @{ MyResourceKeyProperty1 = 'MyValue1' }
                    ExpectedExist    = $true
                }
                @{
                    Description      = 'the current state omits the key'
                    MockCurrentState  = @{}
                    ExpectedExist    = $false
                }
                @{
                    Description      = 'GetCurrentState() returns false with the key'
                    MockCurrentState  = @{ MyResourceKeyProperty1 = 'MyValue1'; _exist = $false }
                    ExpectedExist    = $false
                }
                @{
                    Description      = 'GetCurrentState() returns true without the key'
                    MockCurrentState  = @{ _exist = $true }
                    ExpectedExist    = $true
                }
            )
        }

        It 'Should return <ExpectedExist> when <Description>' -ForEach $existCases {
            InModuleScope -Parameters $_ -ScriptBlock {
                $mockResourceBaseInstance.MyResourceKeyProperty1 = 'MyValue1'
                $mockResourceBaseInstance.MockCurrentState = $MockCurrentState

                $mockResourceBaseInstance._exist = $true
                $getResult = $mockResourceBaseInstance.Get()

                $getResult.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                $getResult._exist | Should-Be -Expected $ExpectedExist
                $mockResourceBaseInstance.Test() | Should-Be -Expected $ExpectedExist

                $mockResourceBaseInstance._exist = $false
                $mockResourceBaseInstance.Get()._exist | Should-Be -Expected $ExpectedExist
                $mockResourceBaseInstance.Test() | Should-Be -Expected (-not $ExpectedExist)
            }
        }

        Context 'When desired _exist is false and other properties are configured' {
            BeforeAll {
                $mockExistWithPropsScript = @'
using module DscResource.Base

class MyMockExistWithProperties : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty()]
    [System.Boolean]
    $_exist = $true

    [DscProperty(NotConfigurable)]
    [System.Collections.Hashtable[]]
    $Reasons

    hidden [System.Collections.Hashtable] $MockCurrentState = @{}
    hidden [System.Collections.Hashtable] $LastNormalizedProperties
    hidden [System.Collections.Hashtable] $LastAssertedProperties
    hidden [System.Collections.Hashtable] $LastModifiedProperties

    hidden [void] NormalizeProperties([System.Collections.Hashtable] $properties)
    {
        $this.LastNormalizedProperties = $properties.Clone()
    }

    hidden [void] AssertProperties([System.Collections.Hashtable] $properties)
    {
        $this.LastAssertedProperties = $properties.Clone()
    }

    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        return $this.MockCurrentState.Clone()
    }

    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        $this.LastModifiedProperties = $properties.Clone()
    }
}

$script:mockExistWithPropsInstance = [MyMockExistWithProperties]::new()
'@

                InModuleScope -ScriptBlock ([Scriptblock]::Create($mockExistWithPropsScript))
            }

            It 'Should test true, report no reasons, skip Modify(), and still pass all properties to NormalizeProperties() and AssertProperties() when absent' {
                InModuleScope -ScriptBlock {
                    $mockExistWithPropsInstance.MyResourceKeyProperty1 = 'ops'
                    $mockExistWithPropsInstance.MyResourceProperty2 = 'Operations'
                    $mockExistWithPropsInstance._exist = $false
                    $mockExistWithPropsInstance.MockCurrentState = @{}
                    $mockExistWithPropsInstance.LastNormalizedProperties = $null
                    $mockExistWithPropsInstance.LastAssertedProperties = $null
                    $mockExistWithPropsInstance.LastModifiedProperties = $null

                    $getResult = $mockExistWithPropsInstance.Get()

                    $getResult._exist | Should-BeFalse
                    $getResult.Reasons | Should-BeCollection -Count 0
                    $mockExistWithPropsInstance.LastNormalizedProperties.MyResourceProperty2 | Should-Be -Expected 'Operations'
                    $mockExistWithPropsInstance.LastAssertedProperties.MyResourceProperty2 | Should-Be -Expected 'Operations'
                    $mockExistWithPropsInstance.Test() | Should-BeTrue
                    $mockExistWithPropsInstance.CachedDesiredState.Keys | Should-BeCollection -Count 3

                    $mockExistWithPropsInstance.Set()

                    $mockExistWithPropsInstance.LastModifiedProperties | Should-BeNull
                }
            }

            It 'Should report only _exist in Reasons and pass only _exist = false to Modify() when the object exists with different properties' {
                InModuleScope -ScriptBlock {
                    $mockExistWithPropsInstance.MyResourceKeyProperty1 = 'ops'
                    $mockExistWithPropsInstance.MyResourceProperty2 = 'Operations'
                    $mockExistWithPropsInstance._exist = $false
                    $mockExistWithPropsInstance.MockCurrentState = @{
                        MyResourceKeyProperty1 = 'ops'
                        MyResourceProperty2    = 'OldDescription'
                    }
                    $mockExistWithPropsInstance.LastNormalizedProperties = $null
                    $mockExistWithPropsInstance.LastAssertedProperties = $null
                    $mockExistWithPropsInstance.LastModifiedProperties = $null

                    $getResult = $mockExistWithPropsInstance.Get()

                    $getResult._exist | Should-BeTrue
                    $getResult.MyResourceProperty2 | Should-Be -Expected 'OldDescription'
                    $getResult.Reasons | Should-BeCollection -Count 1
                    $getResult.Reasons[0].Code | Should-Be -Expected 'MyMockExistWithProperties:MyMockExistWithProperties:_exist'
                    $mockExistWithPropsInstance.Test() | Should-BeFalse

                    $mockExistWithPropsInstance.Set()

                    $mockExistWithPropsInstance.LastModifiedProperties.Keys.Count | Should-Be -Expected 1
                    $mockExistWithPropsInstance.LastModifiedProperties.ContainsKey('_exist') | Should-BeTrue
                    $mockExistWithPropsInstance.LastModifiedProperties._exist | Should-BeFalse
                }
            }

            It 'Should still enforce other properties when the resource excludes _exist' {
                InModuleScope -ScriptBlock {
                    $resource = [System.Activator]::CreateInstance($mockExistWithPropsInstance.GetType())
                    $resource.MyResourceKeyProperty1 = 'ops'
                    $resource.MyResourceProperty2 = 'Operations'
                    $resource._exist = $false
                    $resource.ExcludeDscProperties = @('_exist')
                    $resource.MockCurrentState = @{
                        MyResourceKeyProperty1 = 'ops'
                        MyResourceProperty2    = 'OldDescription'
                    }

                    $getResult = $resource.Get()

                    $getResult.Reasons | Should-BeCollection -Count 1
                    $getResult.Reasons[0].Code | Should-Be -Expected 'MyMockExistWithProperties:MyMockExistWithProperties:MyResourceProperty2'
                    $resource.Test() | Should-BeFalse

                    $resource.Set()

                    $resource.LastModifiedProperties.Keys | Should-BeCollection -Count 1
                    $resource.LastModifiedProperties.MyResourceProperty2 | Should-Be -Expected 'Operations'
                }
            }

            It 'Should respect _exist passed to Compare() together with the resource exclusions' {
                InModuleScope -ScriptBlock {
                    $resource = [System.Activator]::CreateInstance($mockExistWithPropsInstance.GetType())
                    $resource.ExcludeDscProperties = @('MyResourceKeyProperty1')
                    $resource.CachedDesiredState = @{
                        MyResourceKeyProperty1 = 'ops'
                        MyResourceProperty2    = 'Operations'
                        _exist                 = $false
                    }
                    $currentState = @{
                        MyResourceKeyProperty1 = 'other'
                        MyResourceProperty2    = 'OldDescription'
                        _exist                 = $true
                    }

                    $differences = $resource.Compare($currentState, @('_exist'))

                    $differences | Should-NotBeNull
                    $differences | Should-BeCollection -Count 1
                    $differences[0].Property | Should-Be -Expected 'MyResourceProperty2'
                    $differences[0].ExpectedValue | Should-Be -Expected 'Operations'
                }
            }
        }
    }
}

Describe 'ResourceBase\Test()' -Tag 'Test' {
    BeforeAll {
        Mock -CommandName Get-ClassName -MockWith {
            # Only return localized strings for this class name.
            @('ResourceBase')
        }
    }

    Context 'When the system is in the desired state' {
        BeforeAll {
            $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    MyMockResource () {}
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

            InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
            InModuleScope -ScriptBlock {
                $script:getMethodCallCount = 0

                $mockResourceBaseInstance | Add-Member -MemberType ScriptMethod -Name 'Get' -Value {
                    $script:getMethodCallCount++
                } -Force
            }
        }

        It 'Should have correctly instantiated the resource class' {
            InModuleScope -ScriptBlock {
                Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
            }
        }

        It 'Should return $true' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Test() | Should-BeTrue
                $script:getMethodCallCount | Should-Be -Expected 1
            }
        }
    }

    Context 'When the system is not in the desired state' {
        BeforeAll {
            $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    MyMockResource () {}
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

            InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
            InModuleScope -ScriptBlock {
                $script:getMethodCallCount = 0

                $mockResourceBaseInstance | Add-Member -MemberType ScriptMethod -Name 'Get' -Value {
                    $script:getMethodCallCount++
                } -Force

                $mockResourceBaseInstance.PropertiesNotInDesiredState = @(
                    @{
                        Property      = 'MyResourceProperty2'
                        ExpectedValue = 'MyValue1'
                        ActualValue   = 'MyValue'
                    }
                )
            }
        }

        It 'Should have correctly instantiated the resource class' {
            InModuleScope -ScriptBlock {
                Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
            }
        }

        It 'Should return $false' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Test() | Should-BeFalse
                $script:getMethodCallCount | Should-Be -Expected 1
            }
        }

        Context 'When Microsoft DSC runs the resource' {
            BeforeAll {
                Mock -CommandName Write-Information
            }

            BeforeEach {
                $previousTraceLevel = $env:DSC_TRACE_LEVEL
                $env:DSC_TRACE_LEVEL = 'info'
            }

            AfterEach {
                $env:DSC_TRACE_LEVEL = $previousTraceLevel
            }

            It 'Should name the property that is not in the desired state without its value' {
                InModuleScope -ScriptBlock {
                    $mockResourceBaseInstance.Test() | Should-BeFalse
                }

                Should-Invoke -CommandName Write-Information -Exactly -Times 1 -Scope It
                Should-Invoke -CommandName Write-Information -Exactly -Times 1 -Scope It -ParameterFilter {
                    $MessageData -eq "The property 'MyResourceProperty2' of resource 'MyMockResource' is not in the desired state. (RB0017)"
                }
            }
        }

        Context 'When Microsoft DSC does not run the resource' {
            BeforeAll {
                Mock -CommandName Write-Information
            }

            BeforeEach {
                $previousTraceLevel = $env:DSC_TRACE_LEVEL
                $env:DSC_TRACE_LEVEL = $null
            }

            AfterEach {
                $env:DSC_TRACE_LEVEL = $previousTraceLevel
            }

            It 'Should not write an information message' {
                InModuleScope -ScriptBlock {
                    $mockResourceBaseInstance.Test() | Should-BeFalse
                }

                Should-NotInvoke -CommandName Write-Information -Scope It
            }
        }
    }
}

Describe 'ResourceBase\Set()' -Tag 'Set' {
    BeforeAll {
        Mock -CommandName Get-ClassName -MockWith {
            # Only return localized strings for this class name.
            @('ResourceBase')
        }
    }

    Context 'When the system is in the desired state' {
        BeforeAll {
            $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty()]
    [System.String]
    $MyResourceProperty3

    MyMockResource () {}
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

            InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
            InModuleScope -ScriptBlock {
                $script:testMethodCallCount = 0
                $script:modifyMethodCallCount = 0

                $mockResourceBaseInstance | Add-Member -MemberType ScriptMethod -Name 'Test' -Value {
                    $script:testMethodCallCount++
                    # Test() Passed
                    return $true
                } -Force -PassThru |
                    Add-Member -MemberType ScriptMethod -Name 'Modify' -Value {
                        $script:modifyMethodCallCount++
                    } -Force
            }
        }

        It 'Should have correctly instantiated the resource class' {
            InModuleScope -ScriptBlock {
                Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
            }
        }

        It 'Should not set any property' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Set()

                $script:testMethodCallCount | Should-Be -Expected 1
                $script:modifyMethodCallCount | Should-Be -Expected 0
            }
        }
    }

    Context 'When the system is not in the desired state' {
        BeforeAll {
            $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty()]
    [System.String]
    $MyResourceProperty3

    MyMockResource () {}
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

            InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
            InModuleScope -ScriptBlock {
                $script:testMethodCallCount = 0
                $script:modifyMethodCallCount = 0

                $mockResourceBaseInstance | Add-Member -MemberType ScriptMethod -Name 'Test' -Value {
                    $script:testMethodCallCount++
                    # Test() Failed
                    return $false
                } -Force -PassThru |
                    Add-Member -MemberType ScriptMethod -Name 'Modify' -Value {
                        $script:modifyMethodCallCount++
                    } -Force

                $mockResourceBaseInstance.PropertiesNotInDesiredState = @(
                    @{
                        Property      = 'MyResourceProperty2'
                        ExpectedValue = 'MyNewValue1'
                        ActualValue   = 'MyValue1'
                    }
                )
            }

            Mock -CommandName ConvertFrom-CompareResult -MockWith {
                return @{
                    MyResourceProperty2 = 'MyNewValue1'
                }
            }
        }

        It 'Should have correctly instantiated the resource class' {
            InModuleScope -ScriptBlock {
                Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
            }
        }

        It 'Should set the correct property' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Set()

                $script:testMethodCallCount | Should-Be -Expected 1
                $script:modifyMethodCallCount | Should-Be -Expected 1
            }
        }

        Context 'When Microsoft DSC runs the resource' {
            BeforeAll {
                Mock -CommandName Write-Verbose
            }

            BeforeEach {
                $previousTraceLevel = $env:DSC_TRACE_LEVEL
                $env:DSC_TRACE_LEVEL = 'debug'
            }

            AfterEach {
                $env:DSC_TRACE_LEVEL = $previousTraceLevel
            }

            It 'Should name the property to set without its value' {
                InModuleScope -ScriptBlock {
                    $mockResourceBaseInstance.Set()
                }

                Should-Invoke -CommandName Write-Verbose -Exactly -Times 1 -Scope It -ParameterFilter {
                    $Message -eq "The property 'MyResourceProperty2' will be set. (RB0018)"
                }

                Should-NotInvoke -CommandName Write-Verbose -Scope It -ParameterFilter {
                    $Message -match 'MyNewValue1'
                }
            }
        }

        Context 'When Microsoft DSC does not run the resource' {
            BeforeAll {
                Mock -CommandName Write-Verbose
            }

            BeforeEach {
                $previousTraceLevel = $env:DSC_TRACE_LEVEL
                $env:DSC_TRACE_LEVEL = $null
            }

            AfterEach {
                $env:DSC_TRACE_LEVEL = $previousTraceLevel
            }

            It 'Should write the property to set with its value' {
                InModuleScope -ScriptBlock {
                    $mockResourceBaseInstance.Set()
                }

                Should-Invoke -CommandName Write-Verbose -Exactly -Times 1 -Scope It -ParameterFilter {
                    $Message -eq "The property 'MyResourceProperty2' will be set to 'MyNewValue1'. (RB0006)"
                }
            }
        }
    }
}

Describe 'ResourceBase\GetSetResult()' -Tag 'GetSetResult' {
    BeforeAll {
        Mock -CommandName Get-ClassName -MockWith {
            # Only return localized strings for this class name.
            @('ResourceBase')
        }

        $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockSetResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty()]
    [System.String]
    $MyResourceProperty3

    hidden [System.Collections.Hashtable] $System = @{
        MyResourceKeyProperty1 = 'MyValue1'
        MyResourceProperty2    = 'MyValue2'
        MyResourceProperty3    = 'MyValue3'
    }

    hidden [System.Int32] $ReadCount
    hidden [System.Int32] $ModifyCount

    MyMockSetResource () {}

    static [System.Tuple[MyMockSetResource, System.String[]]] Set([MyMockSetResource] $instance)
    {
        return $instance.GetSetResult($false)
    }

    static [System.Tuple[MyMockSetResource, System.String[]]] Set([MyMockSetResource] $instance, [System.Boolean] $whatIf)
    {
        return $instance.GetSetResult($whatIf)
    }

    hidden [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        $this.ReadCount++

        return $this.System.Clone()
    }

    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        $this.ModifyCount++

        foreach ($name in $properties.Keys)
        {
            $this.System[$name] = $properties[$name]
        }
    }
}

$script:mockSetResourceType = [MyMockSetResource]
'@

        InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
    }

    BeforeEach {
        InModuleScope -ScriptBlock {
            $script:mockResourceBaseInstance = @{
                MyResourceKeyProperty1 = 'MyValue1'
                MyResourceProperty2    = 'MyNewValue2'
                MyResourceProperty3    = 'MyNewValue3'
            } -as $mockSetResourceType
        }
    }

    Context 'When the system is not in the desired state' {
        It 'Should predict the state for what-if without calling Modify()' {
            InModuleScope -ScriptBlock {
                $result = $mockSetResourceType::Set($mockResourceBaseInstance, $true)

                $result.GetType().GenericTypeArguments | Should-BeCollection -Expected @($mockSetResourceType, [System.String[]])

                $result.Item1.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                $result.Item1.MyResourceProperty2 | Should-Be -Expected 'MyNewValue2'
                $result.Item1.MyResourceProperty3 | Should-Be -Expected 'MyNewValue3'
                $result.Item2 | Should-BeCollection -Expected @('MyResourceProperty2', 'MyResourceProperty3')

                $mockResourceBaseInstance.ModifyCount | Should-Be -Expected 0
                $mockResourceBaseInstance.ReadCount | Should-Be -Expected 1
                $mockResourceBaseInstance.System.MyResourceProperty2 | Should-Be -Expected 'MyValue2'
            }
        }

        It 'Should return the new state and the changed properties' {
            InModuleScope -ScriptBlock {
                $result = $mockSetResourceType::Set($mockResourceBaseInstance)

                $result.GetType().GenericTypeArguments | Should-BeCollection -Expected @($mockSetResourceType, [System.String[]])

                $result.Item1.MyResourceProperty2 | Should-Be -Expected 'MyNewValue2'
                $result.Item1.MyResourceProperty3 | Should-Be -Expected 'MyNewValue3'
                $result.Item2 | Should-BeCollection -Expected @('MyResourceProperty2', 'MyResourceProperty3')

                $mockResourceBaseInstance.ModifyCount | Should-Be -Expected 1
            }
        }

        It 'Should report the same result for what-if as for the change' {
            InModuleScope -ScriptBlock {
                $predicted = $mockResourceBaseInstance.GetSetResult($true)
                $actual = $mockResourceBaseInstance.GetSetResult($false)

                $predicted.Item2 | Should-BeCollection -Expected $actual.Item2

                foreach ($name in @('MyResourceKeyProperty1', 'MyResourceProperty2', 'MyResourceProperty3'))
                {
                    $predicted.Item1.$name | Should-Be -Expected $actual.Item1.$name
                }
            }
        }

        It 'Should return the state that the resource reports after the change' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance | Add-Member -MemberType ScriptMethod -Name 'Modify' -Value {
                    # The system stores a different value than requested.
                    $this.System.MyResourceProperty2 = 'MyAssignedValue2'
                } -Force

                $result = $mockResourceBaseInstance.GetSetResult($false)

                $result.Item1.MyResourceProperty2 | Should-Be -Expected 'MyAssignedValue2'
            }
        }
    }

    Context 'When the system is in the desired state' {
        BeforeEach {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.MyResourceProperty2 = 'MyValue2'
                $mockResourceBaseInstance.MyResourceProperty3 = 'MyValue3'
            }
        }

        It 'Should return the current state and an empty list if what-if is <_>' -ForEach @($true, $false) {
            InModuleScope -Parameters @{ whatIf = $_ } -ScriptBlock {
                $result = $mockResourceBaseInstance.GetSetResult($whatIf)

                $result.Item1.MyResourceProperty2 | Should-Be -Expected 'MyValue2'
                Should-HaveType -Actual $result.Item2 -Expected ([System.String[]])
                $result.Item2.Count | Should-Be -Expected 0
                $mockResourceBaseInstance.ModifyCount | Should-Be -Expected 0
            }
        }
    }

    Context 'When Modify() fails' {
        It 'Should throw the error instead of returning a result' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance | Add-Member -MemberType ScriptMethod -Name 'Modify' -Value {
                    throw 'MockModifyError'
                } -Force

                $null = { $mockResourceBaseInstance.GetSetResult($false) } | Should-Throw -ExceptionMessage '*MockModifyError*'
            }
        }
    }

    Context 'When a resource overrides GetPredictedState()' {
        It 'Should return the state from the override for what-if' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance | Add-Member -MemberType ScriptMethod -Name 'GetPredictedState' -Value {
                    param ($currentState, $differences)

                    $currentState.MyResourceProperty2 = 'MyAssignedValue2'

                    return $currentState
                } -Force

                $result = $mockResourceBaseInstance.GetSetResult($true)

                $result.Item1.MyResourceProperty2 | Should-Be -Expected 'MyAssignedValue2'
                $result.Item2 | Should-BeCollection -Expected @('MyResourceProperty2', 'MyResourceProperty3')
            }
        }
    }
}

Describe 'ResourceBase\PurgeProperties' -Tag 'Purge' {
    BeforeAll {
        Mock -CommandName Get-ClassName -MockWith {
            # Only return localized strings for this class name.
            @('ResourceBase')
        }

        $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockPurge : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String[]]
    $Members

    [DscProperty()]
    [System.String[]]
    $Owners

    [DscProperty()]
    [Nullable[System.Boolean]]
    $_purge

    hidden [System.String[]] $CurrentMembers = @('alice', 'bob', 'mallory')
    hidden [System.String[]] $CurrentOwners = @('root', 'admin')
    hidden [System.Boolean] $ReturnPurge
    hidden [System.Collections.Hashtable[]] $ModifyCalls = @()
    hidden [System.Collections.Hashtable] $LastChange

    MyMockPurge ()
    {
        $this.PurgeProperties = @('Members')
    }

    hidden [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        $currentState = @{
            MyResourceKeyProperty1 = $properties.MyResourceKeyProperty1
            Members                = $this.CurrentMembers
            Owners                 = $this.CurrentOwners
        }

        if ($this.ReturnPurge)
        {
            $currentState._purge = $true
        }

        return $currentState
    }

    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        $this.ModifyCalls += $properties

        if ($properties.ContainsKey('Members'))
        {
            $this.LastChange = $this.GetListChange('Members')
            $kept = @($this.CurrentMembers).Where({ $_ -and $_ -notin $this.LastChange.Remove })
            $this.CurrentMembers = @($kept) + $this.LastChange.Add
        }
    }
}

$script:mockPurgeType = [MyMockPurge]
'@

        InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
    }

    BeforeEach {
        InModuleScope -ScriptBlock {
            $script:mockResourceBaseInstance = @{
                MyResourceKeyProperty1 = 'MyValue1'
            } -as $mockPurgeType
        }
    }

    Context 'When _purge is not set' {
        It 'Should ignore entries that are not in the desired list' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Members = @('bob', 'alice')

                $mockResourceBaseInstance.Test() | Should-BeTrue
                Should-BeFalsy -Actual $mockResourceBaseInstance.PropertiesNotInDesiredState
            }
        }

        It 'Should report the current list with the missing entry as the expected value' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Members = @('alice', 'carol')

                $mockResourceBaseInstance.Test() | Should-BeFalse

                $difference = $mockResourceBaseInstance.PropertiesNotInDesiredState
                $difference | Should-BeCollection -Count 1
                $difference[0].Property | Should-Be -Expected 'Members'
                Should-HaveType -Actual $difference[0].ExpectedValue -Expected ([System.String[]])
                $difference[0].ExpectedValue | Should-BeCollection -Expected @('alice', 'bob', 'mallory', 'carol')
                $difference[0].ActualValue | Should-BeCollection -Expected @('alice', 'bob', 'mallory')
            }
        }

        It 'Should add the missing entry and call Modify() only once' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Members = @('alice', 'carol')

                $mockResourceBaseInstance.Set()
                $mockResourceBaseInstance.Set()

                $mockResourceBaseInstance.ModifyCalls | Should-BeCollection -Count 1
                $mockResourceBaseInstance.ModifyCalls[0].Keys | Should-BeCollection -Expected @('Members')
                $mockResourceBaseInstance.LastChange.Add | Should-BeCollection -Expected @('carol')
                $mockResourceBaseInstance.LastChange.Remove | Should-BeCollection -Count 0
                $mockResourceBaseInstance.CurrentMembers | Should-BeCollection -Expected @('alice', 'bob', 'mallory', 'carol')
            }
        }

        It 'Should add entries to a list that the current state leaves out' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.CurrentMembers = $null
                $mockResourceBaseInstance.Members = @('alice')

                $mockResourceBaseInstance.Set()

                $mockResourceBaseInstance.LastChange.Add | Should-BeCollection -Expected @('alice')
                $mockResourceBaseInstance.CurrentMembers | Should-BeCollection -Expected @('alice')
            }
        }

        It 'Should keep every entry if the desired list is empty' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Members = @()

                $mockResourceBaseInstance.Test() | Should-BeTrue
            }
        }

        It 'Should not compare a list that is excluded' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.ExcludeDscProperties = @('Members')
                $mockResourceBaseInstance.Members = @('carol')

                $mockResourceBaseInstance.Test() | Should-BeTrue
            }
        }

        It 'Should compare every entry of a list that is not in PurgeProperties' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Owners = @('admin')

                $mockResourceBaseInstance.Test() | Should-BeFalse
                $mockResourceBaseInstance.PropertiesNotInDesiredState[0].ExpectedValue | Should-BeCollection -Expected @('admin')
            }
        }
    }

    Context 'When _purge is $false' {
        It 'Should ignore entries that are not in the desired list' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Members = @('alice')
                $mockResourceBaseInstance._purge = $false

                $mockResourceBaseInstance.Test() | Should-BeTrue
            }
        }
    }

    Context 'When _purge is $true' {
        BeforeEach {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance._purge = $true
            }
        }

        It 'Should not report a difference for _purge alone' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Test() | Should-BeTrue
            }
        }

        It 'Should ignore the order of the entries' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Members = @('mallory', 'bob', 'alice')

                $mockResourceBaseInstance.Test() | Should-BeTrue
            }
        }

        It 'Should remove the extra entries and pass only the list to Modify()' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Members = @('alice', 'carol')

                $mockResourceBaseInstance.Set()
                $mockResourceBaseInstance.Set()

                $mockResourceBaseInstance.ModifyCalls | Should-BeCollection -Count 1
                $mockResourceBaseInstance.ModifyCalls[0].Keys | Should-BeCollection -Expected @('Members')
                $mockResourceBaseInstance.ModifyCalls[0].Members | Should-BeCollection -Expected @('alice', 'carol')
                $mockResourceBaseInstance.LastChange.Add | Should-BeCollection -Expected @('carol')
                $mockResourceBaseInstance.LastChange.Remove | Should-BeCollection -Expected @('bob', 'mallory')
                $mockResourceBaseInstance.CurrentMembers | Should-BeCollection -Expected @('alice', 'carol')
            }
        }

        It 'Should remove every entry if the desired list is empty' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Members = @()

                $mockResourceBaseInstance.Set()

                $mockResourceBaseInstance.LastChange.Remove | Should-BeCollection -Expected @('alice', 'bob', 'mallory')
                $mockResourceBaseInstance.CurrentMembers | Should-BeCollection -Count 0
                $mockResourceBaseInstance.Test() | Should-BeTrue
            }
        }

        It 'Should not return _purge from Get()' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.ReturnPurge = $true

                $result = $mockResourceBaseInstance.Get()

                Should-BeNull -Actual $result._purge
                $mockResourceBaseInstance._purge | Should-BeTrue
            }
        }
    }

    Context 'When calling GetListChange()' {
        It 'Should return empty lists before the state is compared' {
            InModuleScope -ScriptBlock {
                $result = $mockResourceBaseInstance.GetListChange('Members')

                $result.Add | Should-BeCollection -Count 0
                $result.Remove | Should-BeCollection -Count 0
            }
        }

        It 'Should return empty lists for a list that is in the desired state' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Members = @('alice')
                $mockResourceBaseInstance.Owners = @('admin')

                $null = $mockResourceBaseInstance.Test()
                $result = $mockResourceBaseInstance.GetListChange('Members')

                $result.Add | Should-BeCollection -Count 0
                $result.Remove | Should-BeCollection -Count 0
            }
        }

        It 'Should return the entries to add and remove for a list that is not in PurgeProperties' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.Owners = @('admin', 'operator')

                $null = $mockResourceBaseInstance.Test()
                $result = $mockResourceBaseInstance.GetListChange('Owners')

                $result.Add | Should-BeCollection -Expected @('operator')
                $result.Remove | Should-BeCollection -Expected @('root')
            }
        }
    }
}

Describe 'ResourceBase\GetPredictedState()' -Tag 'GetPredictedState' {
    BeforeAll {
        Mock -CommandName Get-ClassName -MockWith {
            # Only return localized strings for this class name.
            @('ResourceBase')
        }

        $inModuleScopeScriptBlock = @'
using module DscResource.Base

class MyMockPredictReason
{
    [DscProperty()]
    [System.String]
    $Code

    [DscProperty()]
    [System.String]
    $Phrase
}

class MyMockPredictExist : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty()]
    [System.Boolean]
    $_exist = $true

    MyMockPredictExist () {}
}

class MyMockPredictEnsure : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty()]
    [Ensure]
    $Ensure = [Ensure]::Present

    [DscProperty(NotConfigurable)]
    [MyMockPredictReason[]]
    $Reasons

    MyMockPredictEnsure () {}
}

$script:mockPredictReasonType = [MyMockPredictReason]
$script:mockPredictExistType = [MyMockPredictExist]
$script:mockPredictEnsureType = [MyMockPredictEnsure]
'@

        InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))
    }

    Context 'When there are no differences' {
        It 'Should return the current state unchanged' {
            InModuleScope -ScriptBlock {
                $desired = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                } -as $mockPredictEnsureType

                $current = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                    MyResourceProperty2    = 'MyValue2'
                    Reasons                = @(
                        (@{
                            Code = 'Supplied'
                        } -as $mockPredictReasonType)
                    )
                } -as $mockPredictEnsureType

                $result = $desired.GetPredictedState($current, @())

                $result.MyResourceProperty2 | Should-Be -Expected 'MyValue2'
                $result.Reasons | Should-BeCollection -Count 1
            }
        }
    }

    Context 'When a property differs' {
        It 'Should set the expected value and clear the reasons' {
            InModuleScope -ScriptBlock {
                $desired = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                    MyResourceProperty2    = 'MyNewValue2'
                } -as $mockPredictEnsureType

                $current = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                    MyResourceProperty2    = 'MyValue2'
                    Reasons                = @(
                        (@{
                            Code = 'MyMockPredictEnsure:MyMockPredictEnsure:MyResourceProperty2'
                        } -as $mockPredictReasonType)
                    )
                } -as $mockPredictEnsureType

                $result = $desired.GetPredictedState($current, @(
                        @{
                            Property      = 'MyResourceProperty2'
                            ExpectedValue = 'MyNewValue2'
                            ActualValue   = 'MyValue2'
                        }
                    ))

                Should-HaveType -Actual $result -Expected $mockPredictEnsureType
                $result.MyResourceProperty2 | Should-Be -Expected 'MyNewValue2'
                $result.Reasons | Should-BeNull
            }
        }
    }

    Context 'When an object is created' {
        It 'Should report that the object exists with the desired values' {
            InModuleScope -ScriptBlock {
                $desired = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                    MyResourceProperty2    = 'MyNewValue2'
                } -as $mockPredictExistType

                $current = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                    _exist                 = $false
                } -as $mockPredictExistType

                $result = $desired.GetPredictedState($current, @(
                        @{
                            Property      = '_exist'
                            ExpectedValue = $true
                            ActualValue   = $false
                        }
                        @{
                            Property      = 'MyResourceProperty2'
                            ExpectedValue = 'MyNewValue2'
                            ActualValue   = $null
                        }
                    ))

                $result._exist | Should-BeTrue
                $result.MyResourceProperty2 | Should-Be -Expected 'MyNewValue2'
            }
        }
    }

    Context 'When an object is removed' {
        It 'Should keep only the keys and set _exist to false' {
            InModuleScope -ScriptBlock {
                $desired = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                    MyResourceProperty2    = 'Ignored'
                    _exist                 = $false
                } -as $mockPredictExistType

                $current = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                    MyResourceProperty2    = 'MyValue2'
                } -as $mockPredictExistType

                $result = $desired.GetPredictedState($current, @(
                        @{
                            Property      = '_exist'
                            ExpectedValue = $false
                            ActualValue   = $true
                        }
                    ))

                Should-HaveType -Actual $result -Expected $mockPredictExistType
                $result.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                $result.MyResourceProperty2 | Should-BeNull
                $result._exist | Should-BeFalse
            }
        }

        It 'Should keep only the keys and set Ensure to Absent' {
            InModuleScope -ScriptBlock {
                $desired = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                    Ensure                 = 'Absent'
                } -as $mockPredictEnsureType

                $current = @{
                    MyResourceKeyProperty1 = 'MyValue1'
                    MyResourceProperty2    = 'MyValue2'
                } -as $mockPredictEnsureType

                $result = $desired.GetPredictedState($current, @(
                        @{
                            Property      = 'Ensure'
                            ExpectedValue = [Ensure]::Absent
                            ActualValue   = [Ensure]::Present
                        }
                    ))

                $result.MyResourceKeyProperty1 | Should-Be -Expected 'MyValue1'
                $result.MyResourceProperty2 | Should-BeNull
                $result.Ensure.ToString() | Should-Be -Expected 'Absent'
                $result.Reasons | Should-BeNull
            }
        }
    }
}

Describe 'ResourceBase\EnableDscLogging()' -Tag 'EnableDscLogging' {
    BeforeEach {
        $previousTraceLevel = $env:DSC_TRACE_LEVEL

        # The first module calls the method. The second must keep its preferences.
        $callingModule = New-Module -Name 'MyMockCallingModule' -ScriptBlock {}
        $otherModule = New-Module -Name 'MyMockOtherModule' -ScriptBlock {}

        $getPreferences = {
            @{
                Verbose = [System.String] $VerbosePreference
                Debug   = [System.String] $DebugPreference
            }
        }

        $previousPreferences = & $callingModule $getPreferences
    }

    AfterEach {
        $env:DSC_TRACE_LEVEL = $previousTraceLevel
    }

    It 'Should turn on verbose <Verbose> and debug <Debug> messages when the trace level is ''<TraceLevel>''' -ForEach @(
        @{
            TraceLevel = $null
            Verbose    = $false
            Debug      = $false
        }
        @{
            TraceLevel = 'error'
            Verbose    = $false
            Debug      = $false
        }
        @{
            TraceLevel = 'warn'
            Verbose    = $false
            Debug      = $false
        }
        @{
            TraceLevel = 'info'
            Verbose    = $false
            Debug      = $false
        }
        @{
            TraceLevel = 'debug'
            Verbose    = $true
            Debug      = $false
        }
        @{
            TraceLevel = 'trace'
            Verbose    = $true
            Debug      = $true
        }
    ) {
        $env:DSC_TRACE_LEVEL = $TraceLevel

        InModuleScope -Parameters @{
            SessionState = $callingModule.SessionState
        } -ScriptBlock {
            [ResourceBase]::EnableDscLogging($SessionState)
        }

        $expectedVerbose = if ($Verbose) { 'Continue' } else { $previousPreferences.Verbose }
        $expectedDebug = if ($Debug) { 'Continue' } else { $previousPreferences.Debug }

        $preferences = & $callingModule $getPreferences
        $preferences.Verbose | Should-Be -Expected $expectedVerbose
        $preferences.Debug | Should-Be -Expected $expectedDebug

        $otherPreferences = & $otherModule $getPreferences
        $otherPreferences.Verbose | Should-Be -Expected $previousPreferences.Verbose
        $otherPreferences.Debug | Should-Be -Expected $previousPreferences.Debug

        [System.String] $global:VerbosePreference | Should-Be -Expected $previousPreferences.Verbose
        [System.String] $global:DebugPreference | Should-Be -Expected $previousPreferences.Debug
    }
}

Describe 'ResourceBase\GetDesiredState()' -Tag 'GetDesiredState' {
    BeforeAll {
        Mock -CommandName Get-ClassName -MockWith {
            # Only return localized strings for this class name.
            @('ResourceBase')
        }
    }

    Context 'When retrieving the desired state' {
        BeforeAll {
            $inModuleScopeScriptBlock = @'
using module DscResource.Base

enum MyMockEnum {
    Value1 = 0
    Value2 = 1
    Value3 = 2
}

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty()]
    [Nullable[System.Int32]]
    $MyResourceProperty3

    [DscProperty()]
    [Nullable[System.Boolean]]
    $MyResourceProperty4

    [DscProperty()]
    [MyMockEnum]
    $MyResourceEnumProperty = [MyMockEnum]::Value1

    [DscProperty(NotConfigurable)]
    [System.String]
    $MyResourceReadProperty

    MyMockResource () {}
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

            InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))

            Mock -CommandName Get-DscProperty
        }

        It 'Should have correctly instantiated the resource class' {
            InModuleScope -ScriptBlock {
                Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
            }
        }

        It 'Should call Get-DscProperty with the correct parameters' {
            InModuleScope -ScriptBlock {
                $null = $mockResourceBaseInstance.GetDesiredState()
            }

            Should-Invoke -CommandName Get-DscProperty -Exactly -ParameterFilter {
                $IgnoreZeroEnumValue -eq $true -and
                $HasValue -eq $true
            } -Scope It -Times 1
        }
    }
}

Describe 'ResourceBase\SetCachedKeyProperties()' -Tag 'SetCachedKeyProperties' {
    BeforeAll {
        Mock -CommandName Get-ClassName -MockWith {
            # Only return localized strings for this class name.
            @('ResourceBase')
        }
    }

    Context 'When setting the cached key properties' {
        BeforeAll {
            $inModuleScopeScriptBlock = @'
using module DscResource.Base

enum MyMockEnum {
    Value1 = 0
    Value2 = 1
    Value3 = 2
}

class MyMockResource : ResourceBase
{
    [DscProperty(Key)]
    [System.String]
    $MyResourceKeyProperty1

    [DscProperty()]
    [System.String]
    $MyResourceProperty2

    [DscProperty()]
    [Nullable[System.Int32]]
    $MyResourceProperty3

    [DscProperty()]
    [Nullable[System.Boolean]]
    $MyResourceProperty4

    [DscProperty()]
    [MyMockEnum]
    $MyResourceEnumProperty = [MyMockEnum]::Value1

    [DscProperty(NotConfigurable)]
    [System.String]
    $MyResourceReadProperty

    MyMockResource () {}
}

$script:mockResourceBaseInstance = [MyMockResource]::new()
'@

            InModuleScope -ScriptBlock ([Scriptblock]::Create($inModuleScopeScriptBlock))

            Mock -CommandName Get-DscProperty -MockWith {
                @{
                    MyResourceKeyProperty1 = 'AStringValue'
                }
            }
        }

        It 'Should have correctly instantiated the resource class' {
            InModuleScope -ScriptBlock {
                Should-HaveType -Actual $mockResourceBaseInstance -Expected ([ResourceBase])
            }
        }

        It 'Should return the correct result' {
            InModuleScope -ScriptBlock {
                $mockResourceBaseInstance.SetCachedKeyProperties()

                $mockResourceBaseInstance.CachedKeyProperties.Keys | Should-ContainCollection -Expected 'MyResourceKeyProperty1'
            }

            Should-Invoke -CommandName Get-DscProperty -Exactly -ParameterFilter {
                $Attribute -eq 'Key'
            } -Scope It -Times 1
        }
    }
}
