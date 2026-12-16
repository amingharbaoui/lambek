function Test-LambekKnownExtension {
    param([string] $Extension)

    # Extensions of every kind the machine or the packs know
    $system = Get-LambekSystemVocabulary
    if (-not $script:KnownExtensions) {
        $known = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($list in $system.Kinds.Values) { $known.UnionWith([string[]] $list) }
        foreach ($pack in $script:Packs.Values) { foreach ($list in $pack.Kinds.Values) { $known.UnionWith([string[]] @($list)) } }
        $script:KnownExtensions = $known
    }
    return $script:KnownExtensions.Contains($Extension)
}
