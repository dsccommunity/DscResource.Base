<#
    .SYNOPSIS
        A class with methods that are equal for all class-based resources.

    .DESCRIPTION
        A class with methods that are equal for all class-based resources.

    .NOTES
        This class should be able to be inherited by all DSC resources. This class
        shall not contain any DSC properties, neither shall it contain anything
        specific to only a single resource.
#>

class ResourceBase
{
    # Property for holding localization strings
    hidden [System.Collections.Hashtable] $localizedData = @{}

    # Property for derived class to set properties that should not be enforced.
    hidden [System.String[]] $ExcludeDscProperties = @()

    <#
        Property for derived class to set the list properties that the
        canonical property _purge controls.
    #>
    hidden [System.String[]] $PurgeProperties = @()

    # Property for holding the properties that are not in desired state.
    hidden [System.Collections.Hashtable[]] $PropertiesNotInDesiredState = @()

    # Property for holding the desired state.
    hidden [System.Collections.Hashtable] $CachedDesiredState = $null

    # Property for holding the key properties.
    hidden [System.Collections.Hashtable] $CachedKeyProperties = $null

    # Default constructor
    ResourceBase()
    {
        $this.ImportLocalization($null)
    }

    ResourceBase([System.String] $BasePath)
    {
        $this.ImportLocalization($BasePath)
    }

    hidden [void] ImportLocalization([System.String] $BasePath)
    {
        $getLocalizedDataRecursiveParameters = @{
            ClassName = ($this | Get-ClassName -Recurse)
        }

        if (-not [System.String]::IsNullOrEmpty($BasePath))
        {
            <#
                Passing the base directory of the module that contains the
                derived class.
            #>
            $getLocalizedDataRecursiveParameters.BaseDirectory = $BasePath
        }

        <#
            TODO: When this fails, for example when the localized string file is missing
                the LCM returns the error 'Failed to create an object of PowerShell
                class SqlDatabasePermission' instead of the actual error that occurred.
        #>
        $this.localizedData = Get-LocalizedDataRecursive @getLocalizedDataRecursiveParameters
    }

    <#
        Send Write-Verbose and Write-Debug messages of one module to Microsoft
        DSC. A module calls this once from its module file and passes
        $ExecutionContext.SessionState. DSC sets DSC_TRACE_LEVEL for each
        process it starts. Without it, the preferences stay the same.
    #>
    static [void] EnableDscLogging([System.Management.Automation.SessionState] $sessionState)
    {
        if ($env:DSC_TRACE_LEVEL -in @('debug', 'trace'))
        {
            $sessionState.PSVariable.Set('script:VerbosePreference', 'Continue')
        }

        if ($env:DSC_TRACE_LEVEL -eq 'trace')
        {
            $sessionState.PSVariable.Set('script:DebugPreference', 'Continue')
        }
    }

    <#
        Resources that support export override this method and expose static
        Export() methods on the concrete class. A null filter selects all
        instances. Return an empty array for no matches and throw on failure.
    #>
    hidden [ResourceBase[]] ExportInstances([ResourceBase] $filteringInstance)
    {
        throw ($this.localizedData.ExportInstancesMethodNotImplemented -f $this.GetType().Name)
    }

    <#
        Build a fresh instance from explicitly selected DSC properties.
        Supply the keys and mandatory settings of each existing object.
        Omit credentials and secure strings. A mandatory sensitive property
        can be null only if it declares AllowNull and is not a key.
        Never copy the filter. The caller must also omit sensitive strings
        and check any embedded objects before passing them to this method.
    #>
    hidden [ResourceBase] NewExportInstance([System.Collections.Hashtable] $properties)
    {
        $resourceType = $this.GetType()
        $instance = [System.Activator]::CreateInstance($resourceType)
        $exportable = @{}
        $missingProperties = [System.Collections.Generic.List[System.String]]::new()

        foreach ($property in $resourceType.GetProperties())
        {
            $attribute = [System.Attribute]::GetCustomAttribute($property, [DscProperty])

            if ($null -eq $attribute)
            {
                continue
            }

            # Check the declared type even when a collection is empty.
            $propertyType = $property.PropertyType
            $types = @($propertyType, $propertyType.GetElementType()) + $propertyType.GetGenericArguments()

            if ($types -contains [PSCredential] -or $types -contains [SecureString])
            {
                $allowsNull = $property.IsDefined([System.Management.Automation.AllowNullAttribute], $false)

                if ($attribute.Key -or ($attribute.Mandatory -and -not $allowsNull))
                {
                    # The export cannot supply a required secret.
                    $missingProperties.Add($property.Name)
                }
                elseif ($null -ne $instance.($property.Name))
                {
                    $instance.($property.Name) = $null
                }

                continue
            }

            $exportable[$property.Name] = $attribute
        }

        foreach ($entry in $properties.GetEnumerator())
        {
            if (-not $exportable.ContainsKey($entry.Key))
            {
                throw ($this.localizedData.InvalidExportProperty -f $entry.Key, $resourceType.Name)
            }

            # Check values before PowerShell can convert them to the destination type.
            $this.AssertExportValue($entry.Key, $entry.Value)
            $instance.($entry.Key) = $entry.Value
        }

        foreach ($name in $exportable.Keys)
        {
            $attribute = $exportable[$name]

            if ($name -eq 'Ensure' -and -not $properties.ContainsKey($name))
            {
                $instance.Ensure = 'Present'
            }
            elseif ($name -eq '_exist' -and -not $properties.ContainsKey($name))
            {
                $instance._exist = $true
            }
            elseif (($attribute.Key -or $attribute.Mandatory) -and $null -eq $properties[$name])
            {
                $missingProperties.Add($name)
            }

            # Check constructor defaults and the values after type conversion.
            $this.AssertExportValue($name, $instance.$name)
        }

        if ($missingProperties.Count -gt 0)
        {
            $missingProperties.Sort([System.StringComparer]::OrdinalIgnoreCase)
            $message = $this.localizedData.New_ExportInstance_MissingProperty -f
                ($missingProperties -join ', '), $resourceType.Name
            New-InvalidDataException -ErrorId 'RB0016' -Message $message
        }

        return $instance
    }

    hidden [void] AssertExportValue([System.String] $name, [System.Object] $value)
    {
        $items = $value

        if ($value -is [System.Collections.IDictionary])
        {
            # Access the dictionary members even if the input has a key named Keys or Values.
            $items = @($value.psbase.Keys) + @($value.psbase.Values)
        }

        foreach ($item in $items)
        {
            if ($item -is [PSCredential] -or $item -is [SecureString])
            {
                $message = $this.localizedData.SensitiveExportValue -f $name, $this.GetType().Name
                New-InvalidDataException -ErrorId 'RB0015' -Message $message
            }
        }
    }

    [ResourceBase] Get()
    {
        $this.SetCachedKeyProperties()

        $this.CachedDesiredState = $this.GetDesiredState()

        $this.Normalize()

        $this.Assert()

        Write-Verbose -Message ($this.localizedData.GetCurrentState -f $this.GetType().Name, ($this.CachedKeyProperties | ConvertTo-Json -Compress))

        $getCurrentStateResult = $this.GetCurrentState($this.CachedKeyProperties)

        $dscResourceObject = [System.Activator]::CreateInstance($this.GetType())

        $currentStateResultKeys = @($getCurrentStateResult.Keys)

        # Set values returned from the derived class' GetCurrentState().
        foreach ($propertyName in $this.PSObject.Properties.Name)
        {
            if ($propertyName -in $currentStateResultKeys -and $null -ne $getCurrentStateResult.$propertyName)
            {
                $dscResourceObject.$propertyName = $getCurrentStateResult.$propertyName
            }
        }

        $keyPropertyAddedToCurrentState = $false

        # Set key property values unless it was returned from the derived class' GetCurrentState().
        foreach ($propertyName in $this.CachedKeyProperties.Keys)
        {
            if ($propertyName -notin $currentStateResultKeys)
            {
                # Add the key value to the instance to be returned.
                $dscResourceObject.$propertyName = $this.$propertyName
                $getCurrentStateResult.$propertyName = $this.$propertyName

                $keyPropertyAddedToCurrentState = $true
            }
        }

        if (($this | Test-DscProperty -Name 'Ensure') -and -not $getCurrentStateResult.ContainsKey('Ensure'))
        {
            # Evaluate if we should set Ensure property.
            if ($keyPropertyAddedToCurrentState)
            {
                <#
                    A key property was added to the current state, assume its because
                    the object did not exist in the current state. Set Ensure to Absent.
                #>
                $dscResourceObject.Ensure = [Ensure]::Absent
                $getCurrentStateResult.Ensure = [Ensure]::Absent
            }
            else
            {
                $dscResourceObject.Ensure = [Ensure]::Present
                $getCurrentStateResult.Ensure = [Ensure]::Present
            }
        }

        if (($this | Test-DscProperty -Name '_exist') -and -not $getCurrentStateResult.ContainsKey('_exist'))
        {
            <#
                Evaluate the canonical Microsoft DSC property _exist the same way
                as Ensure. A key property that was added to the current state means
                that the object did not exist.
            #>
            $dscResourceObject._exist = -not $keyPropertyAddedToCurrentState
            $getCurrentStateResult._exist = -not $keyPropertyAddedToCurrentState
        }

        if ($this | Test-DscProperty -Name '_purge')
        {
            # The canonical property _purge is write-only, so never return it.
            $dscResourceObject._purge = $null
        }

        <#
            Returns all enforced properties not in desired state, or $null if
            all enforced properties are in desired state.
        #>
        $this.PropertiesNotInDesiredState = $this.Compare($getCurrentStateResult, @())

        <#
            Return the correct values for Reasons property if the derived DSC resource
            has such property and it hasn't been already set by GetCurrentState().
        #>
        if (($this | Test-DscProperty -Name 'Reasons') -and -not $getCurrentStateResult.ContainsKey('Reasons'))
        {
            # Always return an empty array if all properties are in desired state.
            $dscResourceObject.Reasons = $this.PropertiesNotInDesiredState |
                Resolve-Reason -ResourceName $this.GetType().Name |
                ConvertFrom-Reason
        }

        # Return properties.
        return $dscResourceObject
    }

    [void] Set()
    {
        Write-Debug -Message ($this.localizedData.SetDesiredState -f $this.GetType().Name)

        if ($this.Test())
        {
            Write-Debug -Message $this.localizedData.NoPropertiesToSet
            return
        }

        # $this.PropertiesNotInDesiredState was set by the Get() method.
        # The Get() method is called by Test().
        $propertiesToModify = $this.PropertiesNotInDesiredState | ConvertFrom-CompareResult

        foreach ($property in $propertiesToModify.Keys)
        {
            if ($env:DSC_TRACE_LEVEL)
            {
                # The value can be a secret that dsc does not print itself.
                Write-Verbose -Message ($this.localizedData.SetPropertyWithoutValue -f $property)
            }
            else
            {
                Write-Verbose -Message ($this.localizedData.SetProperty -f $property, $propertiesToModify.$property)
            }
        }

        <#
            Call the Modify() method with the properties that should be enforced
            and are not in desired state.
        #>
        $this.Modify($propertiesToModify)
    }

    <#
        Returns the state after Set() and the names of the properties that
        changed, as [System.Tuple[<ResourceClass>, System.String[]]]. A
        resource calls it from its static Set() methods. For what-if, pass
        $true to return the predicted state without calling Modify().
    #>
    hidden [System.Object] GetSetResult([System.Boolean] $whatIf)
    {
        $state = $null

        if ($whatIf)
        {
            Write-Debug -Message ($this.localizedData.PredictDesiredState -f $this.GetType().Name)

            $state = $this.Get()
        }
        else
        {
            $this.Set()
        }

        # Read the differences before the next Get(), which finds none.
        [System.Collections.Hashtable[]] $differences = @($this.PropertiesNotInDesiredState).Where({ $_ })
        [System.String[]] $names = @($differences.ForEach({ $_.Property }) | Sort-Object)

        if ($whatIf)
        {
            $state = $this.GetPredictedState($state, $differences)
        }
        else
        {
            $state = $this.Get()
        }

        return New-DscResultTuple -Type @($this.GetType(), [System.String[]]) -Value @($state, $names)
    }

    <#
        Returns the state that Set() would leave behind. The parameter
        currentState is the result of Get() and differences holds the
        properties that are not in the desired state.

        Override this method if a change has effects that ResourceBase cannot
        know, such as a value that the system assigns.
    #>
    hidden [ResourceBase] GetPredictedState([ResourceBase] $currentState, [System.Collections.Hashtable[]] $differences)
    {
        $names = $differences.ForEach({ $_.Property })

        $isRemoved = ('_exist' -in $names -and -not $this._exist) -or
            ('Ensure' -in $names -and [System.String] $this.Ensure -eq 'Absent')

        if ($isRemoved)
        {
            # Only the keys are left of an object that is removed.
            $removed = [System.Activator]::CreateInstance($this.GetType())
            $keys = $this | Get-DscProperty -Attribute 'Key'

            foreach ($name in $keys.Keys)
            {
                $removed.$name = $keys.$name
            }

            if ('_exist' -in $names)
            {
                $removed._exist = $false
            }
            else
            {
                $removed.Ensure = $this.Ensure
            }

            return $removed
        }

        foreach ($difference in $differences)
        {
            $currentState.($difference.Property) = $difference.ExpectedValue
        }

        if ($differences -and ($this | Test-DscProperty -Name 'Reasons'))
        {
            # The reasons describe the differences that Set() removes.
            $currentState.Reasons = $null
        }

        return $currentState
    }

    <#
        Returns the entries that Modify() must add to and remove from a list
        property, as a hashtable with the keys Add and Remove. Both are empty
        if the list is in the desired state. Without a purge, Remove is empty
        for a property in PurgeProperties.
    #>
    hidden [System.Collections.Hashtable] GetListChange([System.String] $propertyName)
    {
        # $this.PropertiesNotInDesiredState was set by the Get() method.
        $difference = @($this.PropertiesNotInDesiredState).Where({ $_ -and $_.Property -eq $propertyName })
        $expected = @($difference.ExpectedValue).Where({ $null -ne $_ })
        $actual = @($difference.ActualValue).Where({ $null -ne $_ })

        return @{
            Add    = @($expected.Where({ $_ -notin $actual }))
            Remove = @($actual.Where({ $_ -notin $expected }))
        }
    }

    [System.Boolean] Test()
    {
        Write-Debug -Message ($this.localizedData.TestDesiredState -f $this.GetType().Name)

        $null = $this.Get()

        # $this.PropertiesNotInDesiredState was set by the Get() method.
        if ($this.PropertiesNotInDesiredState)
        {
            Write-Verbose -Message $this.localizedData.NotInDesiredState

            if ($env:DSC_TRACE_LEVEL)
            {
                foreach ($property in $this.PropertiesNotInDesiredState)
                {
                    # Name the property only. A value can be a secret.
                    Write-Information -MessageData ($this.localizedData.PropertyNotInDesiredState -f $property.Property, $this.GetType().Name)
                }
            }

            return $false
        }

        Write-Verbose -Message $this.localizedData.InDesiredState
        return $true
    }

    <#
        Returns a hashtable for each enforced property that differs from the
        desired state, or $null if all enforced properties match.

        If the desired _exist value is $false, compare only _exist. If _exist
        is excluded from comparison, the other properties still apply.

        The canonical property _purge is never compared. Unless it is $true,
        a list in PurgeProperties differs only if it lacks a desired entry.
        The expected value is then the current list with the missing entries.

        This method should normally not be overridden.

        This method is only used by Get().
    #>
    hidden [System.Collections.Hashtable[]] Compare([System.Collections.Hashtable] $currentState, [System.String[]] $excludeProperties)
    {
        # $this.CachedDesiredState was set by the Get() method.
        $desiredState = $this.CachedDesiredState
        # _purge changes how lists are compared. It is never a state of its own.
        $excludedProperties = @(($excludeProperties + $this.ExcludeDscProperties + '_purge') | Sort-Object -Unique)

        # Narrow the comparison without changing the cached properties.
        if ($desiredState.ContainsKey('_exist') -and -not $desiredState._exist -and '_exist' -notin $excludedProperties)
        {
            $desiredState = @{
                _exist = $false
            }
        }

        $purge = $desiredState['_purge'] -eq $true

        # A resource opts in by naming one or more lists in PurgeProperties.
        if (-not $purge -and ($null -ne $this.PurgeProperties -and $this.PurgeProperties.Count -gt 0))
        {
            # Change a copy, so that the cached properties keep the desired lists.
            $desiredState = $desiredState.Clone()

            foreach ($name in $this.PurgeProperties)
            {
                if ($desiredState.ContainsKey($name) -and $name -notin $excludedProperties)
                {
                    # Without a purge, only entries that are missing differ.
                    $existing = @($currentState.$name).Where({ $null -ne $_ })
                    $missing = @($desiredState.$name).Where({ $_ -notin $existing })
                    $listType = $this.GetType().GetProperty($name).PropertyType

                    # Keep the declared type, which is also compared.
                    $desiredState.$name = [System.Management.Automation.LanguagePrimitives]::ConvertTo(
                        @($existing) + @($missing),
                        $listType
                    )
                }
            }
        }

        $CompareDscParameterState = @{
            CurrentValues     = $currentState
            DesiredValues     = $desiredState
            Properties        = $desiredState.Keys
            ExcludeProperties = $excludedProperties
            IncludeValue      = $true
            # This is needed to sort complex types.
            SortArrayValues   = $true
        }

        <#
            Returns all enforced properties not in desired state, or $null if
            all enforced properties are in desired state.
        #>
        return (Compare-DscParameterState @CompareDscParameterState)
    }

    # This method should normally not be overridden.
    hidden [void] Assert()
    {
        $this.AssertProperties($this.CachedDesiredState)
    }

    # This method should normally not be overridden.
    hidden [void] Normalize()
    {
        $this.NormalizeProperties($this.CachedDesiredState)
    }

    # This is a private method and should normally not be overridden.
    hidden [System.Collections.Hashtable] GetDesiredState()
    {
        $getDscPropertyParameters = @{
            Attribute           = @(
                'Key'
                'Mandatory'
                'Optional'
            )
            HasValue            = $true
            IgnoreZeroEnumValue = $true
        }

        # Get the properties that has a non-null value and is not of type Read.
        $desiredState = $this | Get-DscProperty @getDscPropertyParameters

        return $desiredState
    }

    # This is a private method and should normally not be overridden.
    hidden [void] SetCachedKeyProperties()
    {
        # Sets the key properties of the resource.
        $this.CachedKeyProperties = $this | Get-DscProperty -Attribute 'Key'
    }

    <#
        This method can be overridden if resource specific property asserts are
        needed. The parameter properties will contain the properties that are
        assigned a value.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('AvoidEmptyNamedBlocks', '')]
    hidden [void] AssertProperties([System.Collections.Hashtable] $properties)
    {
    }

    <#
        This method can be overridden if resource specific property normalization
        is needed. The parameter properties will contain the properties that are
        assigned a value.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('AvoidEmptyNamedBlocks', '')]
    hidden [void] NormalizeProperties([System.Collections.Hashtable] $properties)
    {
    }

    <#
        This method must be overridden by a resource. The parameter properties will
        contain the properties that should be enforced and that are not in desired
        state.
    #>
    hidden [void] Modify([System.Collections.Hashtable] $properties)
    {
        throw $this.localizedData.ModifyMethodNotImplemented
    }

    <#
        This method must be overridden by a resource. The parameter properties will
        contain the key properties.
    #>
    hidden [System.Collections.Hashtable] GetCurrentState([System.Collections.Hashtable] $properties)
    {
        throw $this.localizedData.GetCurrentStateMethodNotImplemented
    }
}
