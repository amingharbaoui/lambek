function Get-LambekProposerForm {
    param([string] $Language)

    # For each word, the other forms of the same base ("delete", "deleting", "remove"...), from the language and the packs
    $groups = @{}
    $baseForms = (Get-LambekLexicon -Language $Language).BaseForms
    foreach ($form in @($baseForms.Keys | Sort-Object)) {
        $base = [string] $baseForms[$form]
        if ($form -notmatch '^[a-z]+$' -or $base -notmatch '^[a-z]+$') { continue }
        if (-not $groups.ContainsKey($base)) { $groups[$base] = [System.Collections.Generic.List[string]]::new(); $groups[$base].Add($base) }
        if (-not $groups[$base].Contains($form)) { $groups[$base].Add($form) }
    }
    $forms = [System.Collections.Generic.Dictionary[string, string[]]]::new([System.StringComparer]::Ordinal)
    foreach ($base in @($groups.Keys | Sort-Object)) {
        $members = [string[]] $groups[$base].ToArray()
        foreach ($member in $members) { $forms[$member] = $members }
    }
    return $forms
}
