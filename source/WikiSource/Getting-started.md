---
Category: Documentation
---

# Getting started

This module provides a base class for creating DSC resources.

Assuming you are using the DscCommunity Sampler template, add `DscResource.Base` to your `RequiredModules.psd1`.

Ensure that your `prefix.ps1` contains `using module .\Modules\DscResource.Base` to import the module.

Add the following into a new file (typical location `source\Classes`):

```powershell
[DscResource()]
class MyDscResource : ResourceBase
{
    <#
        PROPERTIES
    #>

    MyDscResource () : base ($PSScriptRoot)
    {
        $this.ExcludeDscProperties = @()
        $this.FeatureOptionalEnums = $false
    }

    # Required DSC Methods, these call the method in the base class.
    [MyDscResource] Get()
    {
        # Call the base method to return the properties.
        return ([ResourceBase] $this).Get()
    }

    [void] Set()
    {
        # Call the base method to enforce the properties.
        ([ResourceBase] $this).Set()
    }

    [System.Boolean] Test()
    {
        # Call the base method to test all of the properties that should be enforced.
        return ([ResourceBase] $this).Test()
    }

    <#
        Base method Get() call this method to get the current state as a Hashtable.
        The parameter properties contains any DSC properties defined as 'Key'.
    #>
    [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
    }

    <#
        Base method Set() call this method with the properties that should be
        enforced and that are not in desired state.
    #>
    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
    }

    # OPTIONAL
    <#
        This method can be overridden if resource specific property asserts are
        needed. The parameter properties will contain the properties that are
        assigned a value.
    #>
    hidden [void] AssertProperties([System.Collections.Hashtable] $properties)
    {
    }

    <#
        This method can be overridden if resource specific property normalization
        is needed. The parameter properties will contain the properties that are
        assigned a value.
    #>
    hidden [void] NormalizeProperties([System.Collections.Hashtable] $properties)
    {
    }
}
```

## Properties

Value type properties like `Boolean`, `Int`, `UInt` must have their type made
nullable e.g. `[Nullable[System.Boolean]]`.

Reference type properties like `String` are already nullable.

Enums may be used, by default only for properties marked `Key` or `Mandatory`.
There is an optional feature flag available that allows use of Enums for `Optional`
properties without a default value configured.
See [Constructor Properties](#constructor-properties).

### Ensure

The base class ships with an `Ensure` Enum which you may use. This is typically
a mandatory property. If optional it must be set to a default value
e.g. `$Ensure = [Ensure]:Present`.

```powershell
[DscProperty(Mandatory)]
[Ensure]
$Ensure
```

Use `Ensure` if the resource must also work with the Windows Local
Configuration Manager (LCM). See
[Do you need to support the Windows LCM?](#do-you-need-to-support-the-windows-lcm)

### \_exist

_Microsoft DSC_ uses the canonical property `_exist` to describe whether an
object should exist. Use it instead of `Ensure` in new resources written for
_Microsoft DSC_. Existing resources can keep `Ensure`. Declare only one of them.

#### Do you need to support the Windows LCM?

Use `_exist` for new resources that target only _Microsoft DSC_. If the
same resource must also work with the Windows Local Configuration Manager
(LCM), use `Ensure` for now.

- The LCM can't register a resource class that declares `_exist`. It stops
  with the error `PowerShell Desired State Configuration failed to register
  MOF classes` before it calls `Test()`.
- Leaving `_exist` out of the configuration doesn't help if the class
  declares it.
- Windows PowerShell 5.1 still compiles the configuration, so a MOF file
  doesn't show that the resource works.

To check a resource, run `Test-DscConfiguration -ReferenceConfiguration`
with the compiled MOF file on a Windows test machine. Calling the class
methods directly or running `dsc config set` doesn't test the registration
in the LCM.

The same applies to [`_purge`](#_purge), because the cause is the leading
underscore in the name.

#### Declare \_exist

```powershell
[DscProperty()]
[System.Boolean]
$_exist = $true
```

Keep the name in lowercase with the leading underscore, and always set the
default value to `$true`. Without it, `_exist` is `$false` and `Set()` removes
the object when a configuration leaves out the property.

`Get()` sets `_exist` for you. If `GetCurrentState()` returns every key property,
`_exist` is `$true`. If it leaves out a key property, `_exist` is `$false`. To
decide this yourself, return `_exist` from `GetCurrentState()`.

#### Let Microsoft DSC remove the object

When a configuration sets `_exist` to `false`, _Microsoft DSC_ calls `Set()` only
if the resource says that it handles removal. Declare a method with the name
`SetHandlesExist` in your resource class to say so.

```powershell
hidden [void] SetHandlesExist()
{
    # The PowerShell adapter looks for this method by name and never calls it.
}
```

> [!IMPORTANT]
> Declare `SetHandlesExist()` in the resource class itself. The adapter does not
> find the method in a base class. Without it, `dsc config set` stops with the
> error `does not support delete and does not handle _exist as false`.

#### Example that creates and removes a file

`Modify()` receives the desired value of each enforced property that differs
from the current state. If `_exist` is `$false` in those changes, remove the
object. Otherwise create or update it.

When the configuration requests `_exist = $false`, the base class compares
only `_exist`. If the object is already absent, `Modify()` is skipped. If it
exists, `Modify()` receives only `_exist = $false`. You can leave `Content`
and the other properties in place in `NormalizeProperties()`.

If the resource excludes `_exist` from comparison, the base class continues
to compare the other enforced properties.

<!-- markdownlint-disable MD013 -->

```powershell
[DscResource()]
class ExampleFile : ResourceBase
{
    [DscProperty(Key)]
    [System.String] $Path

    [DscProperty()]
    [System.String] $Content

    [DscProperty()]
    [System.Boolean] $_exist = $true

    ExampleFile() : base($PSScriptRoot)
    {
    }

    [ExampleFile] Get()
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

    hidden [void] SetHandlesExist()
    {
        # The PowerShell adapter looks for this method by name and never calls it.
    }

    hidden [System.Collections.Hashtable] GetCurrentState(
        [System.Collections.Hashtable] $properties
    )
    {
        if (-not (Test-Path -LiteralPath $properties.Path -PathType 'Leaf'))
        {
            # Leave out the key to report that the file does not exist.
            return @{}
        }

        return @{
            Path    = $properties.Path
            Content = [System.String] (Get-Content -LiteralPath $properties.Path -Raw -ErrorAction 'Stop')
        }
    }

    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        if ($properties.ContainsKey('_exist') -and -not $properties._exist)
        {
            Remove-Item -LiteralPath $this.Path -ErrorAction 'Stop'
            return
        }

        Set-Content -LiteralPath $this.Path -Value $this.Content -NoNewline -Encoding 'utf8' -ErrorAction 'Stop'
    }
}
```

<!-- markdownlint-enable MD013 -->

This configuration removes the file. Leave out `_exist` or set it to `true` to
create the file instead.

```yaml
$schema: https://aka.ms/dsc/schemas/v3/bundled/config/document.json
resources:
  - name: Remove the example file
    type: ExampleFile/ExampleFile
    properties:
      path: C:\Temp\Example.txt
      _exist: false
```

### \_purge

_Microsoft DSC_ uses the canonical property `_purge` for a resource that
manages a list, such as the members of a group. It says what happens to
entries that exist on the system but aren't in the configuration.

| `_purge`              | Entries that the configuration doesn't list |
| --------------------- | ------------------------------------------- |
| `true`                | Removed                                     |
| `false`, or left out  | Ignored                                     |

Declare the property `_purge` in the resource class. Keep the name in
lowercase with the leading underscore. Don't make the property mandatory
and don't give it a default value.

```powershell
# Applies to Members.
[DscProperty()]
[Nullable[System.Boolean]]
$_purge
```

Declaring `_purge` alone changes nothing. The resource opts in by naming
the lists that `_purge` applies to in
[`PurgeProperties`](#purgeproperties) in the constructor:

```powershell
[DscProperty()]
[System.String[]]
$Members

MyDscResource () : base ($PSScriptRoot)
{
    $this.PurgeProperties = @('Members')
}
```

For the lists in `PurgeProperties`, the base class then does the following:

- It never compares `_purge`, never passes it to `Modify()` and never
  returns it from `Get()`.
- Without a purge, a list differs only if it lacks an entry of the
  configuration. An empty list changes nothing.
- With a purge, an entry that the configuration doesn't list is a
  difference too. An empty list removes every entry.
- The order of the entries never matters.

In `Modify()`, call [`GetListChange()`](#getlistchange) to get the entries
to add and to remove:

```powershell
hidden [void] Modify([System.Collections.Hashtable] $properties)
{
    if ($properties.ContainsKey('Members'))
    {
        $change = $this.GetListChange('Members')

        foreach ($member in $change.Add)
        {
            # Add the member.
        }

        foreach ($member in $change.Remove)
        {
            # Remove the member.
        }
    }
}
```

#### Members, MembersToInclude and MembersToExclude

Many PSDSC resources manage a list with three properties: `Members`,
`MembersToInclude` and `MembersToExclude`. With `Members` in
`PurgeProperties`, `Members` and `_purge` replace the first two:

<!-- markdownlint-disable MD013 - Table -->

| Classic properties                    | With `_purge`                                 |
| ------------------------------------- | --------------------------------------------- |
| `MembersToInclude` (at least these)   | `Members`, with `_purge` left out or `false`  |
| `Members` (only these, remove others) | `Members`, with `_purge` set to `true`        |
| `MembersToExclude` (never these)      | Unchanged, still a property of its own        |

<!-- markdownlint-enable MD013 -->

This configuration adds `alice` and `bob` if they are missing and leaves
every other member alone, like `MembersToInclude`:

```yaml
$schema: https://aka.ms/dsc/schemas/v3/bundled/config/document.json
resources:
  - name: At least these members
    type: MyModule/MyDscResource
    properties:
      name: Operators
      members:
        - alice
        - bob
```

This configuration also removes every member other than `alice` and `bob`,
like the classic `Members`:

```yaml
$schema: https://aka.ms/dsc/schemas/v3/bundled/config/document.json
resources:
  - name: Only these members
    type: MyModule/MyDscResource
    properties:
      name: Operators
      members:
        - alice
        - bob
      _purge: true
```

`_purge` only says what happens to entries that the configuration doesn't
list. To remove `mallory` and leave the other members alone, a resource
still needs a property such as `MembersToExclude`. The base class doesn't
treat that property differently, so the resource handles it as it does
without `_purge`:

```yaml
$schema: https://aka.ms/dsc/schemas/v3/bundled/config/document.json
resources:
  - name: Never these members
    type: MyModule/MyDscResource
    properties:
      name: Operators
      membersToExclude:
        - mallory
```

The base class doesn't check whether `Members` and `MembersToExclude` fit
together. Do that in `AssertProperties()` of the resource:

- With `_purge` set to `true`, `Members` already says exactly who the
  members are. Reject a configuration that also sets `MembersToExclude`,
  as the classic resources do for `Members`.
- Without a purge, `Members` works like `MembersToInclude`, so it can be
  combined with `MembersToExclude`. Reject a configuration that names the
  same entry in both.

> [!IMPORTANT]
> Adding `Members` to `PurgeProperties` in an existing resource changes
> what `Members` means when `_purge` is left out, from "only these" to "at
> least these". That is a breaking change for the resource.

A list that isn't in `PurgeProperties` is compared as before: every entry
must match. Say in the documentation of your resource which properties
`_purge` applies to.

#### Types of the entries

`_purge` works for lists of simple values, such as strings and numbers. It
also works for a list of objects of a class, if the base class can tell
whether two entries are equal and can sort them. The class of the entries
must implement both interfaces:

| Interface                    | Without it                                 |
| ---------------------------- | ------------------------------------------ |
| `System.IEquatable[Object]`  | The list is never in the desired state.    |
| `System.IComparable`         | The order of the entries matters.          |

```powershell
class MyPermission : IComparable, System.IEquatable[Object]
{
    [DscProperty()]
    [System.String]
    $Name

    [DscProperty()]
    [System.String]
    $Access

    [System.Boolean] Equals([System.Object] $object)
    {
        return $object -is [MyPermission] -and
            $object.Name -eq $this.Name -and
            $object.Access -eq $this.Access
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
```

Two entries are equal only if `Equals()` says so. An entry with the same
`Name` and another `Access` is a different entry: `GetListChange()` returns
the desired one in `Add` and, with a purge, the current one in `Remove`.

A list of objects of a class without these interfaces is not supported.

> [!IMPORTANT]
> `_purge` is part of the _Microsoft DSC_ schema and, like `_exist`, is
> only supported with _Microsoft DSC_. It isn't supported with PowerShell
> DSC (PSDSC): the Windows LCM can't register a resource class that
> declares a property with a leading underscore. See
> [Do you need to support the Windows LCM?](#do-you-need-to-support-the-windows-lcm)
> A resource that must also work with PSDSC keeps `Members`,
> `MembersToInclude` and `MembersToExclude` instead.

> [!NOTE]
> `dsc config test` can list `_purge` under `differingProperties` for a
> resource that is in the desired state. _Microsoft DSC_ builds that list
> itself. Read `inDesiredState` for the result of the resource.

### Reasons

The base class will populate the `Reasons` property if the actual state does not
match the current state. If a `Reasons` property is not provided then this is omitted.

To utilize `Reasons` this you must create your own `Reason` class for the module.
This needs to be unique among all the loaded classes (e.g resources) used on the
same target computer.

This is typically is prefixed with the module name. The example below is what is
used in `SqlServerDsc`.

```powershell
<#
    .SYNOPSIS
        The reason a property of a DSC resource is not in desired state.

    .DESCRIPTION
        A DSC resource can have a read-only property `Reasons` that the compliance
        part of Azure AutoManage Machine Configuration uses.
        The property Reasons holds an array of SqlReason. Each SqlReason
        explains why a property of a DSC resource is not in desired state.
#>

class SqlReason
{
    [DscProperty()]
    [System.String]
    $Code

    [DscProperty()]
    [System.String]
    $Phrase
}
```

This is how you would declare the property.

```powershell
[DscProperty(NotConfigurable)]
[SqlReason[]]
$Reasons
```

## Constructor

The constructor above shows the minimum implementation required.
`$PSScriptRoot` is passed down to the base class to update the location of the
localization files. Without this you may see an error when using the resource of
not being able to find localization data. How to use [String Localization](#localization).

### Constructor Properties

The following properties can be set in the constructor.

#### ExcludeDscProperties

By default all `Key`, `Mandatory` and `Optional` DSC properties are enforced in
the base class.
`ExcludeDscProperties` is used to prevent the provided properties from being enforced.
This is in the format of a list of strings.

```powershell
 MyDscResource () : base ($PSScriptRoot)
    {
        $this.ExcludeDscProperties = @(
            'PropertyOne',
            'PropertyTwo'
        )

        $this.FeatureOptionalEnums = $false
    }
```

#### PurgeProperties

`PurgeProperties` names the list properties that the canonical property
[`_purge`](#_purge) applies to. This is in the format of a list of strings.

It is empty by default. By setting it to one or more properties, the
resource opts in to the purge functionality for those lists. A list that
isn't named here is compared as before, also if the resource declares
`_purge`.

```powershell
MyDscResource () : base ($PSScriptRoot)
{
    $this.PurgeProperties = @('Members')
}
```

#### FeatureOptionalEnums

`FeatureOptionalEnums` when enabled will allow the use of Enums for optional
properties where a default value is not set.

These do require special consideration when a default value is not provided,
the Enum must be created with a starting value of 1. Leaving 0 for uninitialized.
This is due to not being able to declare the type as `Nullable` in PowerShell DSC.

```powershell
enum MyEnum
{
    Square = 1
    Circle
}

[DscResource()]
class MyDscResource : ResourceBase
{

    [DscProperty()]
    [MyEnum]
    $MyProperty

    MyDscResource () : base ($PSScriptRoot)
    {
        $this.ExcludeDscProperties = @(
            'PropertyOne',
            'PropertyTwo'
        )

        $this.FeatureOptionalEnums = $true
    }
}
```

## Methods

The two methods you must implement which are `GetCurrentState()` and `Modify()`.
There are two optional methods which you may use these are `AssertProperties()` and
`NormalizeProperties()`. For _Microsoft DSC_, `GetSetResult()` returns the
result of the static `Set()` methods, with what-if. `GetListChange()`
returns the entries to add to and remove from a list.

### GetCurrentState

This method is used to get the current state of the resource based on the passed
key properties. This is called by `Get()`.

The `$properties` argument passed into this method is a hashtable of any
properties marked `Key`.

These properties should normally be used for any arguments on commands called
within this method `$properties.PropertyName` and not using `$this.PropertyName`.

The hashable only needs to return the values that are not `$null`. Any that are
`$null` can be omitted as these are added to the hashtable from the calling
method.

### Modify

This method is used to change the state of the resource being controlled.
This is called by `Set()`.

The `$properties` passed into this method are the ones that need to be enforced and
are not in the desired state. Each one has its desired value, not the current
value.

This function can either be used for any `Set/Add/Remove` behavior, but if this
needs breaking up then additional methods can be created within your class
and called from here.

### AssertProperties

This method is called before getting any state or resources and is used to assert
or validate properties or property sets as this is not available in class-based
DSC resources.

Example uses:

- Checking use of mutually exclusive properties.
- Validating values are correct e.g. StartTime < EndTime.

### NormalizeProperties

This method is used to Normalize any property values that may have been provided
by the user but can be standardized.

Example uses:

- Formatting a file path
- Formatting a URL

### GetListChange

Call this method in `Modify()` with the name of a list property. It
returns a hashtable with two lists:

- `Add` holds the entries that the system lacks.
- `Remove` holds the entries that the system must lose.

Both are empty if the list is in the desired state. For a property in
`PurgeProperties`, `Remove` is empty unless the configuration sets
[`_purge`](#_purge) to `true`. The method also works for a list that isn't
in `PurgeProperties`.

```powershell
$change = $this.GetListChange('Members')
```

### GetSetResult

A resource can declare static `Set()` methods that return the state after
the change and the names of the properties that changed. The overload with
a second parameter supports what-if. Call `GetSetResult()` from both:

```powershell
static [System.Tuple[MyDscResource, System.String[]]] Set([MyDscResource] $instance)
{
    return $instance.GetSetResult($false)
}

static [System.Tuple[MyDscResource, System.String[]]] Set(
    [MyDscResource] $instance,
    [System.Boolean] $whatIf
)
{
    return $instance.GetSetResult($whatIf)
}
```

- `GetSetResult($false)` calls `Set()` and then `Get()`. It returns the
  state that the system reports after the change.
- `GetSetResult($true)` calls `Get()` and never `Modify()`. It returns the
  predicted state: the current state with the desired value of each
  property that differs.
- The list of names is sorted. It's empty if nothing changes.
- For an object that is removed, the predicted state holds only the key
  properties with `_exist` set to `$false`, or `Ensure` set to `Absent`.

Keep the instance method `Set()`. PSDSC and the current PowerShell
adapters call it.

> [!NOTE]
> The PowerShell adapters don't call the static `Set()` methods yet. Until
> they do, `dsc config set --what-if` doesn't use the prediction of the
> resource. Don't add a method named `WhatIf`. The adapter
> reports the what-if capability if it finds that name, but never calls
> the method.

### GetPredictedState

`GetSetResult($true)` calls this method to predict the state for what-if.
Override it if a change has effects that `ResourceBase` can't know, such
as a value that the system assigns. The parameter `$currentState` is the
result of `Get()`. The parameter `$differences` holds a hashtable with
`Property`, `ExpectedValue` and `ActualValue` for each property that isn't
in the desired state.

```powershell
hidden [ResourceBase] GetPredictedState(
    [ResourceBase] $currentState,
    [System.Collections.Hashtable[]] $differences
)
{
    $predictedState = ([ResourceBase] $this).GetPredictedState($currentState, $differences)

    if ($differences.Where({ $_.Property -eq 'Version' }))
    {
        # The service sets the date of each new version.
        $predictedState.ModifiedDate = Get-Date
    }

    return $predictedState
}
```

## Localization

String localization is supported in the base class. This allows the use
of a localization variable in the format `$this.localizedData.MyLocalizedStringKey`
in code and then this be referenced in a `.psd1` file for each language translation.

By default the `en-US` culture must be populated (location `source\en-US`).
The filename must be in the format `ClassName.strings.psd1`. If no strings are
declared then an empty file must be configured.

Example empty strings file.

```powershell
<#
    .SYNOPSIS
        The localized resource strings in English (en-US) for the
        class {ClassName}.
#>

ConvertFrom-StringData @'
'@
```

Example populated strings file.

```powershell
<#
    .SYNOPSIS
        The localized resource strings in English (en-US) for the
        class {ClassName}.
#>

ConvertFrom-StringData @'
    MyLocalizedStringKey = This is a localized string with a passed in value '{0}'. (MD0001)
'@
```

## Messages in Microsoft DSC

_Microsoft DSC_ shows the messages of a resource at the trace level you
pass to `dsc --trace-level`. The PowerShell adapters turn off verbose and
debug messages, so `Write-Verbose` and `Write-Debug` don't reach `dsc` by
default. Add this line to the module file, after the `using module`
statement:

```powershell
[ResourceBase]::EnableDscLogging($ExecutionContext.SessionState)
```

`dsc` sets the environment variable `DSC_TRACE_LEVEL` for each process it
starts. The method reads it and turns on verbose messages for `debug`, and
both verbose and debug messages for `trace`. It only changes the module
that calls it, including the functions outside the class. Without
`DSC_TRACE_LEVEL` nothing changes, so direct calls and PSDSC show the same
messages as before.

Use the command that matches the trace level you want:

| Command in the resource               | Trace level              | Exit code |
|---------------------------------------|--------------------------|-----------|
| `Write-Debug`                         | `TRACE`                  | 0         |
| `Write-Verbose`                       | `DEBUG`                  | 0         |
| `Write-Information`, `Write-Host`     | `INFO`                   | 0         |
| `Write-Warning`                       | `WARN`, shown by default | 0         |
| `Write-Error -ErrorAction 'Continue'` | `ERROR`                  | 0         |
| `Write-Error`, `throw`                | `ERROR`                  | 2         |

The base class writes its own messages the same way. With `info`, `Test()`
names each property that isn't in the desired state:

```text
INFO The property 'StartupType' of resource 'ExampleService' is not in the desired state. (RB0017)
```

> [!WARNING]
> Don't write secrets in a message. `dsc` shows a message to everyone who
> can read its output or logs. A `PSCredential` or `SecureString` only
> shows its type name, but a secret in a `[System.String]` property is
> written as is. For that reason the base class names a changed property
> without its value when `dsc` runs the resource.
