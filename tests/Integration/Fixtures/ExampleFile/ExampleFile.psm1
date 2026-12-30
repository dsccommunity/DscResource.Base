using module DscResource.Base

# Exercise the canonical property _exist with a text file that outlives each DSC process.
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

    static [System.Tuple[ExampleFile, System.String[]]] Set([ExampleFile] $instance)
    {
        return $instance.GetSetResult($false)
    }

    static [System.Tuple[ExampleFile, System.String[]]] Set([ExampleFile] $instance, [System.Boolean] $whatIf)
    {
        return $instance.GetSetResult($whatIf)
    }

    static [void] Delete([ExampleFile] $instance)
    {
        $instance.DeleteInstance()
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
