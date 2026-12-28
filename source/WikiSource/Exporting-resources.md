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

## How DSC calls your resource

When you supply properties to `dsc resource export`, the
`Microsoft.Adapter/PowerShell` adapter creates an instance of your
resource class and sets those properties on it. This instance is the
**filter**. In the examples below, we call it `$resource`.

The adapter calls `Get()`, `Test()` and `Set()` on an instance.
`Export()` is a **static method**. The adapter calls it on the class
and passes the instance as an argument if you supplied properties.

| Operation | Equivalent PowerShell call |
| --- | --- |
| Get | `$resource.Get()` |
| Test | `$resource.Test()` |
| Set | `$resource.Set()` |
| Export with properties | `[ExampleSetting]::Export($resource)` |
| Export without properties | `[ExampleSetting]::Export()` |

Your resource decides how to use each property. For example,
**Credential** lets you connect to a service. **Name** limits the
results to objects with that name.

## Implement both calls

Declare both static `Export()` methods on your resource class. Override
`ExportInstances()` to find the matching objects. Use the parameter and
return types shown in the example below.

- In `Export()`, pass `$null` to `ExportInstances()` to list all objects.
- In `Export($resource)`, pass `$resource` to `ExportInstances()`.
  Return the objects that match all the filter keys the caller supplied.

Your resource inherits `NewExportInstance()` from `ResourceBase`. In
`ExportInstances()`, call `$this.NewExportInstance()` once for each
matching object. Pass a hashtable with the property names and values
you want to export. Each call returns a new instance of your resource
class.

Read the current settings from the target. If you cannot apply a
requested filter, stop with an error before you return any instances.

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

In this example, pass **Group**, **Name** and **Value** to
`NewExportInstance()` for each matching setting. If you omit any of
these properties or pass `$null`, the export stops. The error message
lists the properties that need a value.

If your resource declares **Ensure** and you omit it from the hashtable,
the exported instance has **Ensure** set to `Present`. If it declares
**_exist** instead, the exported instance has **_exist** set to `$true`.
A filter instance also starts with the default value of **_exist**, so do
not treat `$true` as a filter the caller supplied. Check the defaults
that your constructor assigns to other properties. Use nullable types such as
`[Nullable[System.Int32]]` and `[Nullable[System.Boolean]]` to distinguish
a setting you did not read from a value of `0` or `$false`.

## Check the results

Start a new PowerShell session with both modules on `$env:PSModulePath`.

```powershell
using module ExampleSetting

[ExampleSetting]::Export()

$resource = [ExampleSetting]::new()
$resource.Name = 'Retries'
[ExampleSetting]::Export($resource)

$resource.Group = 'Web'
[ExampleSetting]::Export($resource)

$resource.Name = 'Missing'
[ExampleSetting]::Export($resource).Length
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

The first command supplies no properties. The adapter calls
`[ExampleSetting]::Export()` and returns all three settings. The second
command sets **Name** to `Retries` on a resource instance. The adapter
passes that instance to `[ExampleSetting]::Export($resource)`, which
returns the two matching settings.

When you adapt this example, replace the in-memory data with a read from
your target. Test both calls, a partial filter, an empty result and a failed
read. Supply test credentials in a filter and verify that the results leave
the credential and login properties empty.

## Export a required property as null

Suppose your resource, `ExampleBackupJob`, needs two credentials.

- **Credential** lets the resource connect to the backup service.
  The resource needs this account to create a job and to check and
  enforce its settings.
- **JobCredential** specifies the account the backup service uses to
  run the job.

Use **Name** as the key to identify each job. Declare **Destination**
and both credentials as mandatory. Add `[AllowNull()]` to each credential
so the exported configuration can include it with the value `null`.

```powershell
[DscProperty(Key)]
[System.String] $Name

[DscProperty(Mandatory)]
[System.String] $Destination

[DscProperty(Mandatory)]
[AllowNull()]
[PSCredential] $Credential

[DscProperty(Mandatory)]
[AllowNull()]
[PSCredential] $JobCredential

ExampleBackupJob() : base($PSScriptRoot)
{
    $this.ExcludeDscProperties = @('Credential', 'JobCredential')
}
```

Exclude both credentials from the comparison because the service does not
return them. Otherwise, `Test()` always returns `$false` when the user
supplies them.

### Use the service login to list jobs

**Credential** selects the account that connects to the backup service.
**Name** selects the job to export. The service can list jobs without
**JobCredential**.

> [!IMPORTANT]
> If the service requires an explicit login, pass a resource instance
> to `Export()` even when you want to export **all jobs**. Set only
> **Credential** and leave **Name** unset. Calling
> `[ExampleBackupJob]::Export()` supplies no credential.

```powershell
$resource = [ExampleBackupJob]::new()
$resource.Credential = Get-Credential
[ExampleBackupJob]::Export($resource)
```

To export only the `Nightly` job, set **Name** on the same instance.

```powershell
$resource.Name = 'Nightly'
[ExampleBackupJob]::Export($resource)
```

In `ExportInstances()`, the parameter `$filteringInstance` receives
the instance the caller passed as `$resource`. If the caller uses
`Export()` without an argument, `$filteringInstance` is `$null`.

After you validate the filter, use this code to read the jobs. Replace
`Get-BackupJob` with the command for your service. This example assumes
the command uses the current account if the caller omits **Credential**.

```powershell
$readParameters = @{
    ErrorAction = 'Stop'
}

if ($null -ne $filteringInstance)
{
    if ($null -ne $filteringInstance.Credential)
    {
        $readParameters.Credential = $filteringInstance.Credential
    }

    if ($null -ne $filteringInstance.Name)
    {
        $readParameters.Name = $filteringInstance.Name
    }
}

$jobs = Get-BackupJob @readParameters
$instances = foreach ($job in $jobs)
{
    $this.NewExportInstance(@{
        Name        = $job.Name
        Destination = $job.Destination
    })
}

return @($instances)
```

If your service requires an explicit login, check for a usable
credential before you call `Get-BackupJob`. Stop with an error if the
caller did not supply one.

### Check the exported job

Pass only **Name** and **Destination** to `NewExportInstance()`. Leave
both **Credential** and **JobCredential** out of the hashtable. Even
`JobCredential = $null` stops the export with error `RB0014`.

Both credentials are `$null` on the new instance, even if your class
defines default credentials. For a job named `Nightly`, the
_Microsoft DSC_ `3.4.0-preview.6` development build returned these
values in the `properties` section of the exported JSON.

```json
{
  "name": "Nightly",
  "destination": "Archive",
  "credential": null,
  "jobCredential": null
}
```

Both credential properties must be present in the configuration.
`[AllowNull()]` permits `null` as the value of each credential.
The same development build checked both the exported JSON and the
configuration input against these rules. Earlier versions did not
enforce all these checks.

### Before you apply the exported configuration

Supply both credentials before you apply the configuration. In your
resource, validate **Credential** before you check, create or change
a job. Validate **JobCredential** before you create the job or change
the account that runs it. If a required credential is missing, stop
before you make any changes.

`ResourceBase` leaves null properties out of the hashtable it passes to
`AssertProperties()`. Check for each credential by name.

```powershell
hidden [void] AssertProperties([System.Collections.Hashtable] $properties)
{
    if ([System.String]::IsNullOrEmpty($properties.Credential.UserName))
    {
        throw 'Supply Credential to connect to the backup service.'
    }
}

hidden [void] Modify([System.Collections.Hashtable] $properties)
{
    if ([System.String]::IsNullOrEmpty($this.JobCredential.UserName))
    {
        throw 'Supply JobCredential before you create or change a job.'
    }

    # Create or change the job here.
}
```

`Get()`, `Test()` and `Set()` all call `AssertProperties()`. `Export()`
does not. `Test()` does not report a missing **JobCredential**.

## Choose how to declare a credential

Leave `PSCredential` and `SecureString` properties out of the hashtable
you pass to `NewExportInstance()`. The same rules apply to arrays and
generic collections that declare either type directly, such as
`[PSCredential[]]` and `[System.Collections.Generic.List[SecureString]]`.

- **Optional property.** The exported JSON can omit the property or
  include it with the value `null`.
- **Mandatory property.** Add `[AllowNull()]` to each property that can
  be empty. If a mandatory credential or secure string lacks this
  attribute, the export stops with error `RB0016`.
- **Key property.** Use a key that you can safely export. A credential
  or secure string as a key causes error `RB0016` even with
  `[AllowNull()]`.

Supply values for all other keys and mandatory settings.

> [!WARNING]
> _Microsoft DSC_ can also pass an explicit null to the resource during
> configuration. As the resource author, check for a usable credential
> before each operation that needs it. Tell users which credentials to
> supply before they apply an export.

In _Windows PowerShell 5.1_, omitting a mandatory credential prevents
compilation. An explicit null compiles, but the Local Configuration
Manager rejects it during application before any resource method runs.
This also happens with `[AllowNull()]`. Supply a valid credential.

## Check for secrets before you export

Before you call `NewExportInstance()`, check the values you plan to
export. Remove sign-in names, passwords and other secrets stored as text.
Check nested objects and collections too. For example, a dictionary can
contain a connection string with a password.
