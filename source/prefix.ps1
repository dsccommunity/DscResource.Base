$script:dscResourceCommonModulePath = Join-Path -Path $PSScriptRoot -ChildPath 'Modules/DscResource.Common'
Import-Module -Name $script:dscResourceCommonModulePath

$script:localizedData = Get-LocalizedData -DefaultUICulture 'en-US'

# Send the Write-Verbose and Write-Debug messages of this module to Microsoft DSC.
[ResourceBase]::EnableDscLogging($ExecutionContext.SessionState)
