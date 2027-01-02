# Change log for DscResource.Base

The format is based on and uses the types of changes according to [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `ResourceBase`
  - Add `ExportInstances()` for resources that support Microsoft DSC export
    with or without a filter. Add `NewExportInstance()` to report missing
    keys and mandatory settings and reject credentials and secure strings
    in lists and dictionaries.
    If omitted, `Ensure` defaults to `Present` even with a different enum.
  - Support the canonical _Microsoft DSC_ property `_exist`. `Get()` reports
    whether the object exists, the same way as for `Ensure`, so `Test()` and
    `Set()` can create or remove it. `NewExportInstance()` defaults `_exist`
    to `$true` if omitted.
  - Add integration tests for `Get()`, `Test()` and `Set()`. Cover optional
    and read-only properties, embedded instances, `Ensure`, `Reasons`,
    repeated writes and failures during validation, reads and writes
    ([issue #6](https://github.com/dsccommunity/DscResource.Base/issues/6)).
  - Add `EnableDscLogging()` so `dsc --trace-level` shows the
    `Write-Verbose` and `Write-Debug` messages of the base class and of
    each module that calls it. `Test()` names each property that is not in
    the desired state as an information message
    ([issue #75](https://github.com/dsccommunity/DscResource.Base/issues/75)).
  - Add `GetSetResult()` for the static `Set()` methods of _Microsoft DSC_.
    It returns the state after the change and the names of the changed
    properties. For what-if it returns the predicted state without calling
    `Modify()`. Override `GetPredictedState()` if a change has effects
    that `ResourceBase` can't know
    ([issue #74](https://github.com/dsccommunity/DscResource.Base/issues/74)).
  - Support the canonical _Microsoft DSC_ property `_purge` for the lists
    that a resource names in `PurgeProperties`. Without a purge, entries
    that the configuration doesn't list are ignored. With `_purge` set to
    `$true` they are removed. `_purge` itself is never compared, passed to
    `Modify()` or returned from `Get()`. Add `GetListChange()` to get the
    entries that `Modify()` must add and remove
    ([issue #70](https://github.com/dsccommunity/DscResource.Base/issues/70)).
- Private functions
  - Add `New-DscResultTuple` to create a tuple with the type of the
    resource class.
- Wiki
  - Show how to return a result from the static `Set()` methods and how to
    predict the state for what-if.
  - Show how to add `_purge` to a resource that manages a list and how to
    use `GetListChange()` in `Modify()`. Compare `Members` and `_purge`
    with `Members`, `MembersToInclude` and `MembersToExclude`. State that
    `_purge` isn't supported with PowerShell DSC. Explain which interfaces
    the class of an entry needs in a list of objects.
  - Warn that the Windows LCM can't register a resource class that declares
    `_exist` and recommend `Ensure` for a resource that must also work
    with it
    ([issue #80](https://github.com/dsccommunity/DscResource.Base/issues/80)).
  - Show how to register a resource and export it with PowerShell or
    `dsc`. Explain how the PowerShell adapter calls the static `Export()`
    methods, which properties to pass to `NewExportInstance()` and how to
    reject unsupported filters. Show how to list backup jobs with a
    service login and export both mandatory credentials as `null`.
  - Show how to add `_exist` to a resource and why the resource class must
    declare `SetHandlesExist()` before _Microsoft DSC_ can remove an object.
  - Explain which command to use for each trace level of _Microsoft DSC_
    and warn against secrets in messages.

### Changed

- `ResourceBase`
  - When the desired `_exist` is `$false` and comparison includes `_exist`,
    `ResourceBase.Compare()` checks only that property. An absent object
    is already in the desired state. For an existing object, `Modify()`
    receives only `_exist = $false`
    ([issue #69](https://github.com/dsccommunity/DscResource.Base/issues/69)).
  - `ResourceBase.NewExportInstance()` now exports mandatory credentials,
    secure strings and their collections as `null` if the property declares
    `[AllowNull()]` and is not a key. Supply credentials before use
    ([issue #57](https://github.com/dsccommunity/DscResource.Base/issues/57)).
  - `Set()` names each property it changes without the new value when
    _Microsoft DSC_ runs the resource, so a secret in a string property
    stays out of the trace messages
    ([issue #75](https://github.com/dsccommunity/DscResource.Base/issues/75)).
  - Simplify the `ResourceBase` tests for `Assert()` and `Normalize()`. Verify
    that each passes the cached desired state to its property method
    exactly once
    ([issue #36](https://github.com/dsccommunity/DscResource.Base/issues/36)).
- Contributor tools and documentation
  - Update tests to use _Pester_ 6 syntax.
  - Link to the _DscResource.Common_ source in `CONTRIBUTING.md` so contributors
    can find shared commands on GitHub without building the module locally
    ([issue #46](https://github.com/dsccommunity/DscResource.Base/issues/46)).
  - Use `pwsh` in _VS Code_ terminals and build before tests. Run unit
    tests with or without coverage in isolated jobs using `Invoke-PesterJob`
    from _Viscalyx.Common_ so class changes load on each run
    ([issue #52](https://github.com/dsccommunity/DscResource.Base/issues/52)).
  - Separate `ResourceBase` bug reports from feature requests on _GitHub_
    so contributors can propose changes without supplying logs or
    reproduction steps
    ([issue #51](https://github.com/dsccommunity/DscResource.Base/issues/51)).

### Fixed

- `Get-LocalizedDataRecursive`
  - Raise `DRB0002` when a derived resource omits its localization directory
    or passes an empty path ([#17](https://github.com/dsccommunity/DscResource.Base/issues/17)).

## [2.0.0] - 2025-12-28

### Changed

- `azure-pipelines.yml`
  - Remove `windows-2019` images fixes [#43](https://github.com/dsccommunity/DscResource.Base/issues/43)
  - Move individual tasks to `windows-latest`.
- `ResourceBase`
  - Cache properties not in desired state.
  - Make `Set()` call `Test()` and `Test()` call `Get()`.
  - Remove use of array addition and `ForEach-Object`.
  - Output only relevant state output at Verbose. Fixes [#45](https://github.com/dsccommunity/DscResource.Base/issues/45).

### Removed

- `ResourceBase`
  - Remove `Compare()` method as not used.
  - Removed feature flags and alternate behavior.

## [1.4.0] - 2025-05-24

### Removed

- Removed `Clear-ZeroedEnumPropertyValue` as it was moved and implemented
  the `Get-DscProperty` command in the _DscResource.Common_ module.

### Added

- Wiki
  - How to use this base class. Fixes [#5](https://github.com/dsccommunity/DscResource.Base/issues/5)
  and [#19](https://github.com/dsccommunity/DscResource.Base/issues/19).
  - Add WikiContent to release assets.

### Changed

- `ResourceBase`
  - Refactor `GetDesiredState` method to handle zeroed enum values using
    `Get-DscProperty` when the property `FeatureOptionalEnums` is set to
    `$true`.
  - Remove calls to `Assert()` and `Normalize()` in `Test()` and `Set()` fixes [#35](https://github.com/dsccommunity/DscResource.Base/issues/35).

### Fixed

- build.yaml
  - Add `Generate_Wiki_Content`, `Generate_Wiki_Sidebar`, `Clean_Markdown_Metadata`
docs tasks. Fixes [#32](https://github.com/dsccommunity/DscResource.Base/issues/32).
- `ResourceBase`
  - Add check for properties not being `$null` fixes [#30](https://github.com/dsccommunity/DscResource.Base/issues/30).
  - Comment typo's.

## [1.3.0] - 2025-03-15

### Added

- `ResourceBase`
  - Added a new method `NormalizeProperties` that can be overridden in a
    derived class to provide custom normalization logic. This method can
    be used to normalize the properties of a desired state prior to the
    methods `AssertProperties`, `GetCurrentState`, and `Modify` being called.
    Default there is no normalization of properties. Fixes [issue #27](https://github.com/dsccommunity/DscResource.Base/issues/27).

## [1.2.1] - 2025-02-03

### Changed

- `Clear-ZeroedEnumPropertyValue`
  - Fixed enum type check.

## [1.2.0] - 2025-02-02

### Added

- `ResourceBase`
  - Add optional feature flag to handle using Enums as optional properties.
    This requires setting the starting value of the Enum to 1 so it is
    initialized as 0. Fixes [Issue #22](https://github.com/dsccommunity/DscResource.Base/issues/22).

    To use, set `$this.FeatureOptionalEnums = $true` in your class constructor.
- `Clear-ZeroedEnumPropertyValue`
  - Added private function to remove enums with a zero value from a hashtable.

### Changed

- `ResourceBase`
  - Add feature flag to allow use of enums on optional properties.
- `RequiredModules`
  - Add PlatyPS
- `Resolve-Dependency`
  - Add latest config
- `build.yaml`
  - Move docs to own task
  - Remove `VersionedOutputDirectory` as default value is `True`
- `build.ps1`
  - Update from Sampler
- `Resolve-Dependency.ps1`
  - Update from Sampler

### Fixed

- `Get-LocalizedDataRecursive`
  - Switch `throw` to use `TerminatingError` [issue #16](https://github.com/dsccommunity/DscResource.Base/issues/16)

## [1.1.2] - 2024-08-17

### Fixed

- Correcting module manifest and help file description.
- Update build pipeline to use GitVersion v5.

## [1.1.1] - 2024-06-11

### Fixed

- DscResource.Base
  - Test results is now found for the HQRM tests when run in the pipeline.
- `ResourceBase`
  - Fixed style changed.

### Changed

- DscResource.Base
  - Move code coverage task in the pipeline to use task `PublishCodeCoverageResults@2`.
- `Get-LocalizedDataRecursive`
  - Move strings to localized versions ([issue #7](https://github.com/dsccommunity/DscResource.Base/issues/7)).
  - Fix various formatting issues

## [1.1.0] - 2023-02-26

### Added

- DscResource.Base
  - A new private function `ConvertFrom-Reason` was added which takes an
    array of `[Reason]` and coverts it to an array of `[System.Collections.Hashtable]`.

### Changed

- DscResource.Base
  - Enable Pester's new code coverage method.
  - The private function `ConvertTo-Reason` was renamed `Resolve-Reason`.
- `ResourceBase`
  - The property `Reasons` in derived class-based resources is now expected
    to use the type `[System.Collections.Hashtable[]]` ([issue #4](https://github.com/dsccommunity/DscResource.Base/issues/4)).

### Fixed

- DscResource.Base
  - Correct pipeline definition id for status badges in README.md.
- `ResourceBase`
  - Increased code coverage.

## [1.0.0] - 2022-12-31

### Added

- Added the first version of `ResourceBase`.
