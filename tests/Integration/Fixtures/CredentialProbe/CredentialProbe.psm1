[DscResource()]
class CredentialProbe
{
    [DscProperty(Key)]
    [string] $Path

    [DscProperty(Mandatory)]
    [AllowNull()]
    [PSCredential] $Credential

    [DscProperty(NotConfigurable)]
    [string] $CredentialState

    hidden [string] GetRequestedState()
    {
        if ($null -eq $this.Credential)
        {
            return 'Null'
        }

        if ($this.Credential.UserName -cne 'DscDiagnosticUser' -or
            $this.Credential.Password.Length -ne 32)
        {
            throw 'The resource received an unexpected diagnostic credential.'
        }

        return 'Credential'
    }

    [CredentialProbe] Get()
    {
        [System.IO.File]::AppendAllLines("$($this.Path).calls", [string[]] @('Get'))

        $current = [CredentialProbe]::new()
        $current.Path = $this.Path
        if ([System.IO.File]::Exists($this.Path))
        {
            $current.CredentialState = [System.IO.File]::ReadAllText($this.Path)
        }

        return $current
    }

    [bool] Test()
    {
        $requested = $this.GetRequestedState()
        [System.IO.File]::AppendAllLines("$($this.Path).calls", [string[]] @("Test $requested"))

        return [System.IO.File]::Exists($this.Path) -and
            [System.IO.File]::ReadAllText($this.Path) -ceq $requested
    }

    [void] Set()
    {
        $requested = $this.GetRequestedState()
        [System.IO.File]::AppendAllLines("$($this.Path).calls", [string[]] @("Set $requested"))
        [System.IO.File]::WriteAllText($this.Path, $requested)
    }

    static [CredentialProbe[]] Export()
    {
        $probe = [CredentialProbe]::new()
        $probe.Path = $env:DSC_CREDENTIAL_DIAGNOSTIC_EXPORT_PATH
        if (-not [System.IO.File]::Exists($probe.Path))
        {
            throw 'Set must create the diagnostic fixture before export.'
        }

        [System.IO.File]::AppendAllLines("$($probe.Path).calls", [string[]] @('Export'))
        return @($probe)
    }
}
