<#
    .SYNOPSIS
        Creates a tuple with the exact types that are passed.

    .DESCRIPTION
        Creates a tuple with the exact types that are passed. The class
        ResourceBase uses it to return a result from a static operation
        method of a derived class, for example
        [System.Tuple[<DerivedClass>, System.String[]]].

    .PARAMETER Type
        The type of each tuple item, in order.

    .PARAMETER Value
        The value of each tuple item, in the same order as the parameter Type.

    .EXAMPLE
        New-DscResultTuple -Type @([System.Boolean], [System.String[]]) -Value @($true, @('Name'))

        Returns a tuple of type [System.Tuple[System.Boolean, System.String[]]].

    .OUTPUTS
        [System.Object]

    .NOTES
        The base class does not know the derived class when it is compiled.
        [System.Tuple]::Create() would return a tuple of ResourceBase, and
        PowerShell cannot convert that to a tuple of the derived class.
#>
function New-DscResultTuple
{
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The function only creates an object.')]
    [CmdletBinding()]
    [OutputType([System.Object])]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Type[]]
        $Type,

        # A tuple item can be null or an empty list.
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [AllowNull()]
        [System.Object[]]
        $Value
    )

    if ($Type.Count -ne @($Value).Count)
    {
        $message = $script:localizedData.NewDscResultTuple_CountMismatch -f $Type.Count, @($Value).Count

        New-ArgumentException -ArgumentName 'Value' -Message $message
    }

    $tupleType = [System.Type]::GetType(('System.Tuple`{0}' -f $Type.Count)).MakeGenericType($Type)
    $arguments = [System.Object[]]::new($Type.Count)

    for ($index = 0; $index -lt $Type.Count; $index++)
    {
        if ($null -ne $Value[$index])
        {
            # The constructor does not convert a wrapped object or an Object[] list.
            $arguments[$index] = [System.Management.Automation.LanguagePrimitives]::ConvertTo($Value[$index], $Type[$index])
        }
    }

    return [System.Activator]::CreateInstance($tupleType, $arguments)
}
