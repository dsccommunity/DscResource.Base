<#
    .SYNOPSIS
        The localized resource strings in English (en-US) for the
        class ResourceBase.
#>

ConvertFrom-StringData @'
    GetCurrentState = Getting the current state for resource '{0}' using the key property '{1}'. (RB0001)
    TestDesiredState = Determining the current state for resource '{0}'. (RB0002)
    SetDesiredState = Setting the desired state for resource '{0}'. (RB0003)
    NotInDesiredState = The current state is not the desired state. (RB0004)
    InDesiredState = The current state is the desired state. (RB0005)
    SetProperty = The property '{0}' will be set to '{1}'. (RB0006)
    NoPropertiesToSet = All properties are in desired state. (RB0007)
    ModifyMethodNotImplemented = An override for the method Modify() is not implemented in the resource. (RB0008)
    GetCurrentStateMethodNotImplemented = An override for the method GetCurrentState() is not implemented in the resource. (RB0009)
    ExportInstancesMethodNotImplemented = Resource '{0}' must override ExportInstances() to support export. (RB0012)
    InvalidExportProperty = Cannot export property '{0}' of resource '{1}'. Specify a DSC property that does not hold credentials or secure strings. (RB0014)
    SensitiveExportValue = Cannot export a credential or secure string in property '{0}' of resource '{1}'. (RB0015)
    New_ExportInstance_MissingProperty = Cannot export resource '{1}'. Required data is missing for {0}. (RB0016)
    PropertyNotInDesiredState = The property '{0}' of resource '{1}' is not in the desired state. (RB0017)
    SetPropertyWithoutValue = The property '{0}' will be set. (RB0018)
    PredictDesiredState = Predicting the state of resource '{0}' without changing it. (RB0019)
    DeleteInstanceMissingProperty = Cannot delete resource '{0}' because it has neither the property _exist nor Ensure. Add one of them or override DeleteInstance(). (RB0020)
'@
