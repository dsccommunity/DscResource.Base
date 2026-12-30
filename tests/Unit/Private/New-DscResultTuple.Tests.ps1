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
}

AfterAll {
    $PSDefaultParameterValues.Remove('InModuleScope:ModuleName')

    # Unload the module being tested so that it doesn't impact any other tests.
    Get-Module -Name $script:dscModuleName -All | Remove-Module -Force
}

Describe 'New-DscResultTuple' -Tag 'Private' {
    Context 'When passing a value for each type' {
        It 'Should return a tuple of the exact types' {
            InModuleScope -ScriptBlock {
                $result = New-DscResultTuple -Type @([System.Boolean], [System.String], [System.String[]]) -Value @($true, 'Value', @('One', 'Two'))

                Should-HaveType -Actual $result -Expected ([System.Tuple[System.Boolean, System.String, System.String[]]])

                $result.Item1 | Should-BeTrue
                $result.Item2 | Should-Be -Expected 'Value'
                $result.Item3 | Should-BeCollection -Expected @('One', 'Two')
            }
        }

        It 'Should use the derived type for a value typed as its base class' {
            InModuleScope -ScriptBlock {
                [System.Exception] $value = [System.ArgumentException]::new('Message')

                $result = New-DscResultTuple -Type @($value.GetType(), [System.String[]]) -Value @($value, [System.String[]] @())

                Should-HaveType -Actual $result -Expected ([System.Tuple[System.ArgumentException, System.String[]]])
            }
        }
    }

    Context 'When a value is null or an empty list' {
        It 'Should keep the null value and the empty list' {
            InModuleScope -ScriptBlock {
                $result = New-DscResultTuple -Type @([System.String], [System.String[]]) -Value @($null, [System.String[]] @())

                $result.Item1 | Should-BeNull
                Should-HaveType -Actual $result.Item2 -Expected ([System.String[]])
                $result.Item2.Count | Should-Be -Expected 0
            }
        }
    }

    Context 'When the number of values differs from the number of types' {
        It 'Should throw the correct error' {
            InModuleScope -ScriptBlock {
                $expectedMessage = $script:localizedData.NewDscResultTuple_CountMismatch -f 2, 1

                {
                    New-DscResultTuple -Type @([System.String], [System.String]) -Value @('One')
                } | Should-Throw -ExceptionMessage "$expectedMessage*"
            }
        }
    }
}
