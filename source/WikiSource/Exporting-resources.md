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

Each exported result describes one existing object. Include its keys and
the current values of its mandatory settings. For mandatory credentials
and secure strings, see
[Export a required property as null](#export-a-required-property-as-null).
Choose the optional settings that users need to apply the configuration.
Keep values such as `$false` and `0`.

> [!IMPORTANT]
> Never export credentials, passwords, authentication usernames, tokens or
> other secrets. Keep them out of errors and logs too. Build each result from
> a list of safe properties. Never return the filter or copy every property
> from `Get()`.

For example, a resource might use an optional port number to read an
object from a service. To decide whether to export the port number,
consider how users will apply the configuration.

- To update the object in the same service, users might need the original
  port number. Without it, the resource could connect to the wrong service.
  For example for backup and restore, the resource might need to connect to
  the same service to restore the object. In that case, include the original
  port number in the exported object.
- To create the same object in other services, users might need a different
  port number for each service. In that case, it might be safe to omit the
  original port number from the exported object.
- If you are unsure whether users need the original port number, include
  it in the export. Users can check the port number and change it if
  necessary before they apply the configuration.

`ExcludeDscProperties` controls comparisons and can include keys. It cannot
tell you which properties to export.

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

Use the filter to narrow the search and connect to the target. Read the
actual settings from the target. If you cannot apply a requested filter,
stop with an error before you return any instances.

Document which properties callers can filter on. Leave optional filter keys
unset by default. A default value can make an omitted key look like a filter.

> [!WARNING]
> Use `Microsoft.Adapter/PowerShell` for filtered exports. The
> `Microsoft.Adapter/WindowsPowerShell` adapter calls `Export()` without
> passing the filter and can return every instance.

Return a typed array even for a single match. If nothing matches, return an
empty array. If the read fails, throw a terminating error so callers can tell
a failed read from an empty result. Avoid returning partial results.

> [!NOTE]
> In _Microsoft DSC_ `3.4.0-preview.6`, the PowerShell adapter can report an
> error and exit with code `2` for an empty export. Keep returning an empty
> array when nothing matches. See
> [PowerShell/DSC#1954](https://github.com/PowerShell/DSC/issues/1954).

## Try a resource with two keys

This example keeps three settings in memory. Each setting has a group and
a name. Both groups have a setting called `Retries`, so a caller can select
that name across groups or narrow the search to one group.

Filter by **Group**, **Name** or both. Omit a key to match all its values.
Leave **Value** unset. If you supply **Value** or a blank key, the example
stops with an error. **Credential** is a connection input. The in-memory
example needs no credentials and leaves that property empty in each result.

Make sure the built _DscResource.Base_ module is on `$env:PSModulePath`.
Create an `ExampleSetting` folder under one of the directories on that path.
In this folder, save the following manifest as `ExampleSetting.psd1`.
The PowerShell adapter uses `DscResourcesToExport` to discover the resource.

```powershell
@{
    RootModule           = 'ExampleSetting.psm1'
    ModuleVersion        = '1.0.0'
    GUID                 = '3309fa3c-ff86-4c8d-848c-a2e14af237d1'
    DscResourcesToExport = @('ExampleSetting')
}
```

In the same folder, create the `en-US` subfolder and save `@{}` in
`en-US/ExampleSetting.strings.psd1`. The base class loads this file when
it creates an instance. Save the code below as `ExampleSetting.psm1` next
to the manifest.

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
Use nullable value types such as `[Nullable[System.Int32]]` so you can
distinguish an unread setting from an actual value of `0` or `$false`.

## Check the results

Start a new PowerShell session with both modules on `$env:PSModulePath`.

```powershell
using module ExampleSetting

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

To run the first two exports through _Microsoft DSC_, use the
`Microsoft.Adapter/PowerShell` adapter with a version that supports
filtered export. Use the property names from the adapter schema. In this
example the JSON filter uses `name`.

```powershell
dsc resource export -r ExampleSetting/ExampleSetting
dsc resource export -r ExampleSetting/ExampleSetting -i '{"name":"Retries"}'
```

The first configuration contains all three settings. The second contains
only the two `Retries` settings.

When you adapt this example, replace the in-memory data with a read from
your target. Test both calls, a partial filter, an empty result and a failed
read. Supply test credentials in a filter and verify that the results leave
the credential and login properties empty.

## Export a required property as null

A backup service can list jobs and their destinations without revealing
the password for the account that runs each job. If users must specify
the account when they configure the job, you can keep the property
mandatory and explicitly permit null.

```powershell
[DscProperty(Mandatory)]
[AllowNull()]
[PSCredential] $RunAsCredential
```

You can use a credential from `Export($filter)` to connect to the service.
Pass only safe settings to `NewExportInstance()`. Omit **RunAsCredential**
from the hashtable, even if its value is `$null`. The helper rejects any
entry for a sensitive property.

```powershell
$this.NewExportInstance(@{
    Name        = $job.Name
    Destination = $job.Destination
})
```

The helper clears sensitive defaults on the new instance. The PowerShell
adapter returns these properties for a job named `Nightly`.

```json
{
  "name": "Nightly",
  "destination": "Archive",
  "runAsCredential": null
}
```

The exported JSON **includes** the property. Omitting it would leave out
a required member of the desired-state schema. `[AllowNull()]` permits
the value `null` and keeps the property in the schema's required list.
The _Microsoft DSC_ `3.4.0-preview.6` development build checked exports
against this schema. Earlier versions did not enforce all these checks.

The same rule applies to `SecureString`, arrays and generic collections
with `PSCredential` or `SecureString` as a direct type argument. Declare
`[AllowNull()]` on each mandatory sensitive property that can be empty.
The helper reports `RB0016` for a sensitive key or a mandatory sensitive
property without this attribute. Other keys and mandatory settings still
require values. An optional credential can be absent or null in the JSON.

> [!WARNING]
> _Microsoft DSC_ can also pass an explicit null to the resource during
> configuration. As the resource author, check for a usable credential
> before each operation that needs it. Tell users which credentials to
> supply before they apply an export.

In _Windows PowerShell 5.1_, omitting a mandatory credential prevents
compilation. An explicit null compiles, but the Local Configuration
Manager rejects it during application before any resource method runs.
This also happens with `[AllowNull()]`. Supply a valid credential.

The helper checks values before conversion and in the result, including
array elements and the immediate keys and values of dictionaries. Check
deeper objects and sensitive text, including sign-in names, yourself.
