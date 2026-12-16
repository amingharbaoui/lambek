function Get-LambekWhyElided {
    param([string] $Text, [string] $Language)

    # "parce que il pleut" is said "parce qu'il pleut"
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    if ($general -and $general['Elide']) { foreach ($pair in $general['Elide'].GetEnumerator()) { $Text = [regex]::Replace($Text, "(?<!\p{L})$([regex]::Escape($pair.Key))(?!\p{L})", $pair.Value) } }
    return $Text
}
