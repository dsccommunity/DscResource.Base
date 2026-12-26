using module DscResource.Base

[DscResource()]
class ExampleSetting : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Group

    [DscProperty(Key)]
    [System.String] $Name

    [DscProperty(Mandatory)]
    [Nullable[System.Int32]] $Value

    [DscProperty()]
    [PSCredential] $Credential

    hidden static [System.Collections.Hashtable] $settings = @{
        Web  = @{ Retries = 0; Timeout = 30 }
        Mail = @{ Retries = 3 }
    }

    ExampleSetting() : base($PSScriptRoot)
    {
        $this.ExcludeDscProperties = @('Credential')
    }

    [ExampleSetting] Get()
    {
        return ([ResourceBase] $this).Get()
    }

    hidden [System.Collections.Hashtable] GetCurrentState(
        [System.Collections.Hashtable] $properties
    )
    {
        $current = $properties.Clone()
        $current.Value = [ExampleSetting]::settings[$properties.Group][$properties.Name]

        return $current
    }

    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        [ExampleSetting]::settings[$this.Group][$this.Name] = $properties.Value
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
        $instances = foreach ($groupName in [ExampleSetting]::settings.Keys)
        {
            if ($null -ne $filteringInstance -and $filteringInstance.Group -and
                $filteringInstance.Group -ne $groupName)
            {
                continue
            }

            $groupSettings = [ExampleSetting]::settings[$groupName]

            foreach ($settingName in $groupSettings.Keys)
            {
                if ($null -ne $filteringInstance -and $filteringInstance.Name -and
                    $filteringInstance.Name -ne $settingName)
                {
                    continue
                }

                $this.NewExportInstance(@{
                    Group = $groupName
                    Name  = $settingName
                    Value = $groupSettings[$settingName]
                })
            }
        }

        return @($instances)
    }
}
