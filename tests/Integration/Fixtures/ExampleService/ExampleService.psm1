using module DscResource.Base

# Send Write-Verbose and Write-Debug in this module to dsc.
[ResourceBase]::EnableDscLogging($ExecutionContext.SessionState)

# An in-memory stand-in for the service manager.
$script:services = @{
    Spooler = @{
        StartupType = 'Manual'
        ApiKey      = 'Stored'
    }
}

function Get-ExampleService
{
    [CmdletBinding()]
    [OutputType([System.Collections.Hashtable])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]
        $Name
    )

    # Shown with --trace-level trace.
    Write-Debug -Message "Looking up '$Name' in the service table."

    return $script:services[$Name]
}

# Exercise each message stream that dsc shows at one of its trace levels.
[DscResource()]
class ExampleService : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty()]
    [ValidateSet('Automatic', 'Manual', 'Disabled')]
    [System.String] $StartupType

    # A secret in a string property, to check that no message contains it.
    [DscProperty()]
    [System.String] $ApiKey

    ExampleService() : base($PSScriptRoot)
    {
    }

    [ExampleService] Get()
    {
        return ([ResourceBase] $this).Get()
    }

    [System.Boolean] Test()
    {
        return ([ResourceBase] $this).Test()
    }

    [void] Set()
    {
        ([ResourceBase] $this).Set()
    }

    hidden [System.Collections.Hashtable] GetCurrentState(
        [System.Collections.Hashtable] $properties
    )
    {
        # Shown with --trace-level debug.
        Write-Verbose -Message ($this.localizedData.ReadService -f $properties.Name)

        $service = Get-ExampleService -Name $properties.Name

        if (-not $service)
        {
            # Stops the operation. dsc reports the error and exits with code 2.
            throw ($this.localizedData.ServiceMissing -f $properties.Name)
        }

        return @{
            Name        = $properties.Name
            StartupType = $service.StartupType
            ApiKey      = $service.ApiKey
        }
    }

    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        # Shown with --trace-level info.
        Write-Information -MessageData ($this.localizedData.ChangeStartupType -f $this.Name)

        foreach ($propertyName in $properties.Keys)
        {
            $script:services[$this.Name][$propertyName] = $properties[$propertyName]
        }

        # Shown by default.
        Write-Warning -Message ($this.localizedData.SlowStart -f $this.Name)
    }
}
