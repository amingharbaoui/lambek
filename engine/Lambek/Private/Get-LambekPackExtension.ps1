function Get-LambekPackExtension {
    # The extensions the packs name in their kinds: the common ones, never a rare one of the machine
    $list = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($pack in $script:Packs.Values) {
        foreach ($kind in $pack.Kinds.Values) { foreach ($extension in @($kind)) { [void] $list.Add($extension.ToLowerInvariant()) } }
    }
    return [string[]] @($list)
}
