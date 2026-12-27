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

Describe 'Resolve-Reason' -Tag 'Private' {
    Context 'When passing an empty collection' {
        It 'Should return an empty collection' {
            InModuleScope -ScriptBlock {
                $result = Resolve-Reason -Property @() -ResourceName 'MyResource'

                $result | Should-BeCollection -Count 0
            }
        }
    }

    Context 'When passing a null value' {
        It 'Should return an empty collection' {
            InModuleScope -ScriptBlock {
                $result = Resolve-Reason -Property $null -ResourceName 'MyResource'

                $result | Should-BeCollection -Count 0
            }
        }
    }

    Context 'When passing as named parameter' {
        It 'Should return the correct values in a hashtable' {
            InModuleScope -ScriptBlock {
                $mockProperties = @(
                    @{
                        Property      = 'MyResourceProperty1'
                        ExpectedValue = 'MyNewValue1'
                        ActualValue   = 'MyValue1'
                    },
                    @{
                        Property      = 'MyResourceProperty2'
                        ExpectedValue = @('MyNewValue2', 'MyNewValue3')
                        ActualValue   = @('MyValue2', 'MyValue3')
                    }
                )

                $result = Resolve-Reason -Property $mockProperties -ResourceName 'MyResource'

                $result | Should-BeCollection -Count 2

                $result.Code | Should-ContainCollection -Expected 'MyResource:MyResource:MyResourceProperty1'
                $result.Phrase | Should-ContainCollection -Expected 'The property MyResourceProperty1 should be "MyNewValue1", but was "MyValue1"'

                $result.Code | Should-ContainCollection -Expected 'MyResource:MyResource:MyResourceProperty2'
                $result.Phrase | Should-ContainCollection -Expected 'The property MyResourceProperty2 should be ["MyNewValue2","MyNewValue3"], but was ["MyValue2","MyValue3"]'
            }
        }
    }

    Context 'When passing in the pipeline' {
        It 'Should return the correct values in a hashtable' {
            InModuleScope -ScriptBlock {
                $mockProperties = @(
                    @{
                        Property      = 'MyResourceProperty1'
                        ExpectedValue = 'MyNewValue1'
                        ActualValue   = 'MyValue1'
                    },
                    @{
                        Property      = 'MyResourceProperty2'
                        ExpectedValue = @('MyNewValue2', 'MyNewValue3')
                        ActualValue   = @('MyValue2', 'MyValue3')
                    }
                )

                $result = $mockProperties | Resolve-Reason -ResourceName 'MyResource'

                $result | Should-BeCollection -Count 2

                $result.Code | Should-ContainCollection -Expected 'MyResource:MyResource:MyResourceProperty1'
                $result.Phrase | Should-ContainCollection -Expected 'The property MyResourceProperty1 should be "MyNewValue1", but was "MyValue1"'

                $result.Code | Should-ContainCollection -Expected 'MyResource:MyResource:MyResourceProperty2'
                $result.Phrase | Should-ContainCollection -Expected 'The property MyResourceProperty2 should be ["MyNewValue2","MyNewValue3"], but was ["MyValue2","MyValue3"]'
            }
        }
    }

    Context 'When ExpectedValue has $null for a property' {
        Context 'When on Windows PowerShell' {
            BeforeAll {
                $script:originalPSEdition = $PSVersionTable.PSEdition

                $PSVersionTable.PSEdition = 'Desktop'
            }

            AfterAll {
                $PSVersionTable.PSEdition = $script:originalPSEdition
            }
            It 'Should return the correct values in a hashtable' {
                InModuleScope -ScriptBlock {
                    $mockProperties = @(
                        @{
                            Property      = 'MyResourceProperty1'
                            ExpectedValue = $null
                            ActualValue   = 'MyValue1'
                        }
                    )

                    $result = Resolve-Reason -Property $mockProperties -ResourceName 'MyResource'

                    $result | Should-BeCollection -Count 1

                    $result.Code | Should-ContainCollection -Expected 'MyResource:MyResource:MyResourceProperty1'
                    $result.Phrase | Should-ContainCollection -Expected 'The property MyResourceProperty1 should be "", but was "MyValue1"'
                }
            }
        }
    }

    Context 'When ActualValue has $null for a property' {
        Context 'When on Windows PowerShell' {
            BeforeAll {
                $script:originalPSEdition = $PSVersionTable.PSEdition

                $PSVersionTable.PSEdition = 'Desktop'
            }

            AfterAll {
                $PSVersionTable.PSEdition = $script:originalPSEdition
            }

            It 'Should return the correct values in a hashtable' {
                InModuleScope -ScriptBlock {
                    $mockProperties = @(
                        @{
                            Property      = 'MyResourceProperty1'
                            ExpectedValue = 'MyValue1'
                            ActualValue   = $null
                        }
                    )

                    $result = Resolve-Reason -Property $mockProperties -ResourceName 'MyResource'

                    $result | Should-BeCollection -Count 1

                    $result.Code | Should-ContainCollection -Expected 'MyResource:MyResource:MyResourceProperty1'
                    $result.Phrase | Should-ContainCollection -Expected 'The property MyResourceProperty1 should be "MyValue1", but was ""'
                }
            }
        }
    }

    Context 'When a path property contain double backslash' {
        It 'Should return the correct values in a hashtable' {
            InModuleScope -ScriptBlock {
                $mockProperties = @(
                    @{
                        Property      = 'MyResourcePathProperty'
                        ExpectedValue = 'C:\Temp\MyFolder'
                        ActualValue   = 'C:\Temp\MyNewFolder'
                    }
                )

                $result = Resolve-Reason -Property $mockProperties -ResourceName 'MyResource'

                $result | Should-BeCollection -Count 1

                $result.Code | Should-ContainCollection -Expected 'MyResource:MyResource:MyResourcePathProperty'
                $result.Phrase | Should-ContainCollection -Expected 'The property MyResourcePathProperty should be "C:\Temp\MyFolder", but was "C:\Temp\MyNewFolder"'
            }
        }
    }
}
