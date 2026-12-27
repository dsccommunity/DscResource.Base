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

Describe 'Reason' -Tag 'Reason' {
    Context 'When instantiating the class' {
        It 'Should not throw an error' {
            $script:mockReasonInstance = InModuleScope -ScriptBlock {
                [Reason]::new()
            }
        }

        It 'Should be of the correct type' {
            $mockReasonType = InModuleScope -ScriptBlock { [Reason] }

            Should-HaveType -Actual $mockReasonInstance -Expected $mockReasonType
        }
    }

    Context 'When setting an reading values' {
        It 'Should be able to set value in instance' {
            $mockReasonInstance.Code = '{0}:{0}:Ensure' -f $mockReasonInstance.GetType()
            $mockReasonInstance.Phrase = 'It should be absent, but it was present.'
        }

        It 'Should be able read the values from instance' {
            $mockReasonInstance.Code | Should-Be -Expected ('{0}:{0}:Ensure' -f 'Reason')
            $mockReasonInstance.Phrase = 'It should be absent, but it was present.'
        }
    }
}
