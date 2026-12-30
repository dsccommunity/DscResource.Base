using module DscResource.Base

# Exercise the canonical property _purge with a text file that holds one member on each line.
[DscResource()]
class ExampleGroup : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Path

    [DscProperty()]
    [System.String[]] $Members

    # Applies to Members.
    [DscProperty()]
    [Nullable[System.Boolean]] $_purge

    hidden [System.Int32] $WriteCount
    hidden [System.Collections.Hashtable] $LastChange

    ExampleGroup() : base($PSScriptRoot)
    {
        $this.PurgeProperties = @('Members')
    }

    [ExampleGroup] Get()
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

    hidden [System.String[]] ReadMembers()
    {
        if (-not (Test-Path -LiteralPath $this.Path -PathType 'Leaf'))
        {
            return @()
        }

        return @(Get-Content -LiteralPath $this.Path -ErrorAction 'Stop').Where({ $_ })
    }

    hidden [System.Collections.Hashtable] GetCurrentState(
        [System.Collections.Hashtable] $properties
    )
    {
        return @{
            Path    = $properties.Path
            Members = $this.ReadMembers()
        }
    }

    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        $this.WriteCount++

        if ($properties.ContainsKey('Members'))
        {
            $change = $this.GetListChange('Members')
            $this.LastChange = $change

            # A real resource adds and removes one member at a time here.
            $kept = $this.ReadMembers().Where({ $_ -notin $change.Remove })

            Set-Content -LiteralPath $this.Path -Value (@($kept) + $change.Add) -Encoding 'utf8' -ErrorAction 'Stop'
        }
    }
}
