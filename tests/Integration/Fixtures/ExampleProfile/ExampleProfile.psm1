using module DscResource.Base

enum ExampleMode
{
    Manual = 1
    Automatic
}

class ExampleEndpoint
{
    [DscProperty()]
    [System.String] $Name

    [DscProperty()]
    [Nullable[System.Int32]] $Port

    [System.Collections.Hashtable] ToHashtable()
    {
        return @{
            Name = $this.Name
            Port = $this.Port
        }
    }
}

# Exercise inherited methods without the optional Ensure and Reasons properties.
class ExampleProfile : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty()]
    [System.String] $Label

    [DscProperty()]
    [System.String[]] $Tags

    [DscProperty()]
    [ExampleMode] $Mode

    [DscProperty()]
    [ExampleEndpoint] $Primary

    [DscProperty()]
    [ExampleEndpoint[]] $Replicas

    hidden [System.Collections.Hashtable] $StoredProfile
    hidden [System.Int32] $ReadCount
    hidden [System.Int32] $WriteCount

    ExampleProfile() : base($PSScriptRoot)
    {
    }

    hidden [void] NormalizeProperties([System.Collections.Hashtable] $properties)
    {
        if ($properties.ContainsKey('Label'))
        {
            $properties.Label = $properties.Label.Trim()
        }

        # Compare the endpoint fields with the records in the profile store.
        if ($properties.ContainsKey('Primary'))
        {
            $properties.Primary = $properties.Primary.ToHashtable()
        }

        if ($properties.ContainsKey('Replicas'))
        {
            $properties.Replicas = [System.Collections.Hashtable[]] @(
                foreach ($replica in $properties.Replicas)
                {
                    $replica.ToHashtable()
                }
            )
        }
    }

    hidden [void] AssertProperties([System.Collections.Hashtable] $properties)
    {
        if ([System.String]::IsNullOrWhiteSpace($properties.Name))
        {
            throw [System.ArgumentException]::new('Supply a profile name.')
        }
    }

    hidden [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        $this.ReadCount++

        if ($null -eq $this.StoredProfile)
        {
            throw [System.IO.IOException]::new('The profile store is unavailable.')
        }

        return $this.StoredProfile.Clone()
    }

    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        $this.WriteCount++

        if ($this.StoredProfile.Locked)
        {
            throw [System.UnauthorizedAccessException]::new('The profile is locked.')
        }

        foreach ($entry in $properties.GetEnumerator())
        {
            $this.StoredProfile[$entry.Key] = $entry.Value
        }
    }
}
