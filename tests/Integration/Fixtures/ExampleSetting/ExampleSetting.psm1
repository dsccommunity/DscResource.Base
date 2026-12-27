using module DscResource.Base

class ExampleSettingReason
{
    [DscProperty()]
    [System.String] $Code

    [DscProperty()]
    [System.String] $Phrase
}

[DscResource()]
class ExampleSetting : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Group

    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty(Mandatory)]
    [Nullable[System.Int32]] $Value

    [DscProperty(Mandatory)]
    [Nullable[System.Boolean]] $Enabled

    [DscProperty()]
    [Nullable[System.Boolean]] $Hidden

    [DscProperty()]
    [Ensure] $Ensure = [Ensure]::Present

    [DscProperty(NotConfigurable)]
    [Nullable[System.Boolean]] $IsDefault

    [DscProperty(NotConfigurable)]
    [System.String] $DisplayName

    [DscProperty(NotConfigurable)]
    [ExampleSettingReason[]] $Reasons

    [DscProperty()]
    [PSCredential] $Credential

    [DscProperty(Mandatory)]
    [AllowNull()]
    [PSCredential] $RunAsCredential = [PSCredential]::Empty

    [DscProperty(Mandatory)]
    [AllowNull()]
    [SecureString] $Token = [SecureString]::new()

    [DscProperty(Mandatory)]
    [AllowNull()]
    [PSCredential[]] $Accounts = @([PSCredential]::Empty)

    hidden [System.Int32] $WriteCount
    hidden [System.String[]] $ModifiedProperties

    hidden static [System.Collections.Hashtable] $settings = @{
        Web  = @{
            Retries = @{
                Value   = 0
                Enabled = $true
                Hidden  = $true
            }
            Timeout = @{
                Value   = 30
                Enabled = $true
                Hidden  = $false
            }
        }
        Mail = @{
            Retries = @{
                Value   = 3
                Enabled = $false
                Hidden  = $false
            }
        }
    }

    ExampleSetting() : base($PSScriptRoot)
    {
        # Connection properties are not part of the stored setting.
        $this.ExcludeDscProperties += @('Credential', 'RunAsCredential', 'Token', 'Accounts')
    }

    [ExampleSetting] Get()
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

    hidden [void] NormalizeProperties([System.Collections.Hashtable] $properties)
    {
        # A removed setting has no configurable values to compare.
        if ($properties.Ensure -eq [Ensure]::Absent)
        {
            $properties.Remove('Value')
            $properties.Remove('Enabled')
            $properties.Remove('Hidden')
        }
    }

    hidden [System.Collections.Hashtable] GetCurrentState(
        [System.Collections.Hashtable] $properties
    )
    {
        $groupSettings = [ExampleSetting]::settings[$properties.Group]

        if ($null -eq $groupSettings)
        {
            return @{}
        }

        if (-not $groupSettings.ContainsKey($properties.Name))
        {
            # Keep the stored spelling so the caller can distinguish the returned key from a restored key.
            $storedGroup = [ExampleSetting]::settings.Keys |
                Where-Object -FilterScript { $_ -eq $properties.Group } -ErrorAction 'Stop'

            return @{
                Group = $storedGroup
            }
        }

        $current = $groupSettings[$properties.Name].Clone()
        $current.Group = $properties.Group
        $current.Name = $properties.Name
        $current.IsDefault = $current.Value -eq 0
        $current.DisplayName = '{0}/{1}' -f $properties.Group, $properties.Name

        return $current
    }

    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        $this.WriteCount++
        $this.ModifiedProperties = $properties.Keys
        $groupSettings = [ExampleSetting]::settings[$this.Group]

        if ($properties.Ensure -eq [Ensure]::Absent)
        {
            $groupSettings.Remove($this.Name)
            return
        }

        if ($null -eq $groupSettings)
        {
            $groupSettings = @{}
            [ExampleSetting]::settings[$this.Group] = $groupSettings
        }

        if (-not $groupSettings.ContainsKey($this.Name))
        {
            $groupSettings[$this.Name] = @{
                Hidden = $false
            }
        }

        $setting = $groupSettings[$this.Name]
        foreach ($propertyName in @('Value', 'Enabled', 'Hidden'))
        {
            if ($properties.ContainsKey($propertyName))
            {
                $setting[$propertyName] = $properties[$propertyName]
            }
        }
    }

    static [ExampleSetting[]] Export()
    {
        return [ExampleSetting]::new().ExportInstances($null)
    }

    static [ExampleSetting[]] Export([ExampleSetting] $filteringInstance)
    {
        return [ExampleSetting]::new().ExportInstances($filteringInstance)
    }

    hidden [ResourceBase[]] ExportInstances([ResourceBase] $filteringInstance)
    {
        if ($null -ne $filteringInstance)
        {
            if ($null -ne $filteringInstance.Value)
            {
                throw 'Cannot filter by Value. Use Group or Name.'
            }

            foreach ($key in @('Group', 'Name'))
            {
                $keyValue = $filteringInstance.$key

                if ($null -ne $keyValue -and [System.String]::IsNullOrWhiteSpace($keyValue))
                {
                    throw "Supply a nonblank $key or omit it."
                }
            }

            # Simulate a service that requires a login to look up a name across groups.
            if ($null -ne $filteringInstance.Name -and $null -eq $filteringInstance.Group)
            {
                $connectionCredential = $filteringInstance.Credential

                if ($null -eq $connectionCredential -or
                    [System.String]::IsNullOrWhiteSpace($connectionCredential.UserName) -or
                    $null -eq $connectionCredential.Password -or $connectionCredential.Password.Length -eq 0)
                {
                    throw 'Supply a connection credential to search across groups by name.'
                }
            }
        }

        $instances = foreach ($groupName in [ExampleSetting]::settings.Keys)
        {
            if ($null -ne $filteringInstance -and $null -ne $filteringInstance.Group -and
                $filteringInstance.Group -ne $groupName)
            {
                continue
            }

            $groupSettings = [ExampleSetting]::settings[$groupName]

            foreach ($settingName in $groupSettings.Keys)
            {
                if ($null -ne $filteringInstance -and $null -ne $filteringInstance.Name -and
                    $filteringInstance.Name -ne $settingName)
                {
                    continue
                }

                $setting = $groupSettings[$settingName]
                $this.NewExportInstance(@{
                    Group   = $groupName
                    Name    = $settingName
                    Value   = $setting.Value
                    Enabled = $setting.Enabled
                    Hidden  = $setting.Hidden
                })
            }
        }

        return @($instances)
    }
}
