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

Describe 'ConvertFrom-Reason' -Tag 'Private' {
    Context 'When passing an empty collection' {
        It 'Should return an empty collection' {
            InModuleScope -ScriptBlock {
                $result = ConvertFrom-Reason -Reason @()

                $result | Should-BeCollection -Count 0
            }
        }
    }

    Context 'When passing a null value' {
        It 'Should return an empty collection' {
            InModuleScope -ScriptBlock {
                $result = ConvertFrom-Reason -Reason $null

                $result | Should-BeCollection -Count 0
            }
        }
    }

    Context 'When passing as named parameter' {
        It 'Should return the correct values in a hashtable' {
            InModuleScope -ScriptBlock {
                $firstReason = [Reason] @{
                    Code   = 'MyResource:MyResource:MyResourceProperty1'
                    Phrase = 'The property MyResourceProperty1 should be "MyNewValue1", but was "MyValue1"'
                }

                $secondReason = [Reason] @{
                    Code   = 'MyResource:MyResource:MyResourceProperty2'
                    Phrase = 'The property MyResourceProperty2 should be ["MyNewValue2","MyNewValue3"], but was ["MyValue2","MyValue3"]'
                }

                $mockReason = [Reason[]] @($firstReason, $secondReason)

                $result = ConvertFrom-Reason -Reason $mockReason

                Should-HaveType -Actual $result -Expected ([System.Collections.Hashtable[]])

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
                $firstReason = [Reason] @{
                    Code   = 'MyResource:MyResource:MyResourceProperty1'
                    Phrase = 'The property MyResourceProperty1 should be "MyNewValue1", but was "MyValue1"'
                }

                $secondReason = [Reason] @{
                    Code   = 'MyResource:MyResource:MyResourceProperty2'
                    Phrase = 'The property MyResourceProperty2 should be ["MyNewValue2","MyNewValue3"], but was ["MyValue2","MyValue3"]'
                }

                $mockReason = [Reason[]] @($firstReason, $secondReason)

                $result = $mockReason | ConvertFrom-Reason

                Should-HaveType -Actual $result -Expected ([System.Collections.Hashtable[]])

                $result | Should-BeCollection -Count 2

                $result.Code | Should-ContainCollection -Expected 'MyResource:MyResource:MyResourceProperty1'
                $result.Phrase | Should-ContainCollection -Expected 'The property MyResourceProperty1 should be "MyNewValue1", but was "MyValue1"'

                $result.Code | Should-ContainCollection -Expected 'MyResource:MyResource:MyResourceProperty2'
                $result.Phrase | Should-ContainCollection -Expected 'The property MyResourceProperty2 should be ["MyNewValue2","MyNewValue3"], but was ["MyValue2","MyValue3"]'
            }
        }
    }
}
