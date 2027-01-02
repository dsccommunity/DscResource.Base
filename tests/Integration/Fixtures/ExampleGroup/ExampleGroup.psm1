using module DscResource.Base

# An entry of a list that _purge can handle, because it can be compared and sorted.
class ExampleGroupPermission : IComparable, System.IEquatable[Object]
{
    [DscProperty()]
    [System.String] $Name

    [DscProperty()]
    [System.String] $Access

    [System.Boolean] Equals([System.Object] $object)
    {
        return $object -is [ExampleGroupPermission] -and
            $object.Name -eq $this.Name -and
            $object.Access -eq $this.Access
    }

    [System.Int32] GetHashCode()
    {
        return $this.ToString().GetHashCode()
    }

    [System.Int32] CompareTo([System.Object] $object)
    {
        return [System.String]::Compare($this.ToString(), [System.String] $object)
    }

    [System.String] ToString()
    {
        return '{0}={1}' -f $this.Name, $this.Access
    }
}

<#
    Exercise the canonical property _purge with two text files. The file in Path
    holds one member on each line. The file next to it with the extension
    .permissions holds one permission on each line, as name=access.
#>
[DscResource()]
class ExampleGroup : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Path

    [DscProperty()]
    [System.String[]] $Members

    [DscProperty()]
    [ExampleGroupPermission[]] $Permissions

    # Applies to Members and Permissions.
    [DscProperty()]
    [Nullable[System.Boolean]] $_purge

    hidden [System.Int32] $WriteCount
    hidden [System.Collections.Hashtable] $LastChange

    ExampleGroup() : base($PSScriptRoot)
    {
        $this.PurgeProperties = @('Members', 'Permissions')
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

    hidden [System.String[]] ReadLines([System.String] $filePath)
    {
        if (-not (Test-Path -LiteralPath $filePath -PathType 'Leaf'))
        {
            return @()
        }

        return @(Get-Content -LiteralPath $filePath -ErrorAction 'Stop').Where({ $_ })
    }

    hidden [System.String[]] ReadMembers()
    {
        return $this.ReadLines($this.Path)
    }

    hidden [ExampleGroupPermission[]] ReadPermissions()
    {
        $entries = foreach ($line in $this.ReadLines($this.Path + '.permissions'))
        {
            $name, $access = $line -split '=', 2

            [ExampleGroupPermission] @{
                Name   = $name
                Access = $access
            }
        }

        return @($entries)
    }

    hidden [System.Collections.Hashtable] GetCurrentState(
        [System.Collections.Hashtable] $properties
    )
    {
        return @{
            Path        = $properties.Path
            Members     = $this.ReadMembers()
            Permissions = $this.ReadPermissions()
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

        if ($properties.ContainsKey('Permissions'))
        {
            $change = $this.GetListChange('Permissions')
            $kept = $this.ReadPermissions().Where({ $_ -notin $change.Remove })
            $lines = (@($kept) + $change.Add).ForEach({ $_.ToString() })

            Set-Content -LiteralPath ($this.Path + '.permissions') -Value $lines -Encoding 'utf8' -ErrorAction 'Stop'
        }
    }
}
