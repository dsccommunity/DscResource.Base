---
Category: Documentation
---

# Exporting resources

Add `Export()` when your resource can list the objects it manages. For example,
a resource that manages one setting can export all settings or just the ones
in a group. If the resource can only look up one object by its full key, you
can leave out export. Existing resources keep their usual `Get()`, `Test()`
and `Set()` behavior.

## Decide what to return

Each result describes one existing object. Include the keys that identify it
and its current settings. Keep values such as `$false` and `0`. Use the filter
to narrow the search and connect to the target. Read the actual settings
from the target. If you cannot apply a requested filter, stop with an error
before you return any instances.

> [!IMPORTANT]
> Never export credentials, passwords, authentication usernames, tokens or
> other secrets. Keep them out of errors and logs too. Build each result from
> a list of safe properties. Never return the filter or copy every property
> from `Get()`.

A port used only to connect to the target stays out of the result. A port
that the resource configures belongs in the result. The resource author
knows which role a property plays. `ExcludeDscProperties` controls comparisons
and can include keys, so it cannot tell you what to export.

## Implement both calls

Declare both static methods on the resource class. Use the resource's own
type for the filter and the returned array. Both methods call the same
instance method, `ExportInstances()`. Override it with the exact parameter
and return types shown below.

<!-- markdownlint-disable MD013 -->

| Call | What to return |
| --- | --- |
| `Export()` | All instances. Pass `$null` to `ExportInstances()`. |
| `Export($filter)` | Instances that match all supplied filter keys. |

<!-- markdownlint-enable MD013 -->

Document which properties callers can filter on. Leave optional filter keys
unset by default. A default value can make an omitted key look like a filter.

Return a typed array even for a single match. If nothing matches, return an
empty array. If the read fails, throw a terminating error so callers can tell
a failed read from an empty result. Avoid returning partial results.

## Try a resource with two keys

This example keeps three settings in memory. Each setting has a group and
a name. Both groups have a setting called `Retries`, so a caller can select
that name across groups or narrow the search to one group.

Filter by **Group**, **Name** or both. Omit a key to match all its values.
Leave **Value** unset. If you supply **Value** or a blank key, the example
stops with an error. **Credential** is a connection input. The in-memory
example needs no credentials and leaves that property empty in each result.

Make sure PowerShell can find the built _DscResource.Base_ module. Save this
code as `ExampleSetting.psm1`. Beside it, create the folder `en-US` and save
`@{}` in `en-US/ExampleSetting.strings.psd1`. The base class loads that file
when it creates an instance.

<!-- markdownlint-disable MD013 -->

```powershell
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
```

<!-- markdownlint-enable MD013 -->

The example uses `NewExportInstance()` to create a fresh object of the
derived type for each result. Supply every exportable key and mandatory
property in the hashtable. The helper rejects missing or null values for
these properties. If the resource declares **Ensure** and you omit it,
the helper sets it to `Present`. An explicit state takes precedence.
Check the constructor defaults of all other properties before export.

> [!NOTE]
> The helper clears defaults on properties declared as `PSCredential` or
> `SecureString`, including arrays of those types. It rejects those properties
> in the hashtable, even if they are mandatory. Supply any required credentials
> separately before applying the configuration. The helper checks values and
> array elements before conversion and in the result, including constructor
> defaults. It cannot recognize a secret stored as text or inspect every
> nested object. Check those values yourself.

## Check the results

Start a new PowerShell session in the folder that contains the module and
run these commands.

```powershell
using module ./ExampleSetting.psm1

[ExampleSetting]::Export()

$filter = [ExampleSetting]::new()
$filter.Name = 'Retries'
[ExampleSetting]::Export($filter)

$filter.Group = 'Web'
[ExampleSetting]::Export($filter)

$filter.Name = 'Missing'
[ExampleSetting]::Export($filter).Length
```

The first call returns three settings. The second returns both retry counts.
The third returns only the web setting with a value of `0`. The last command
prints `0` because no setting matches both keys.

When you adapt this example, replace the in-memory data with a read from
your target. Test both calls, a partial filter, an empty result and a failed
read. Supply test credentials in a filter and verify that the results leave
the credential and login properties empty.
