function Get-LambekCodeExtension {
    param([object] $Values, [switch] $Kind)

    # Extensions in lower case with their dot, each one once, in the plain order of their characters.
    # A kind ("image") is the extensions it stands for
    $found = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($value in @($Values)) {
        $extensions = @([string] $value)
        if ($Kind) { $extensions = @(Get-LambekKindExtension -Kind ([string] $value)) }
        foreach ($extension in $extensions) { [void] $found.Add($extension.ToLowerInvariant()) }
    }
    return [string[]] @($found)
}
