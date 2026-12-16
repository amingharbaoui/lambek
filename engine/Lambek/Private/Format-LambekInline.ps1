function Format-LambekInline {
    param([string] $Text, [string] $Language)

    # A sentence said inside another one: without its full stop, and without its capital when it starts with a small word
    # ("Il pleut." in "s'il pleut, ..."); a name keeps its capital
    $Text = "$Text".Trim().TrimEnd('.')
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $small = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($key in 'Speakers', 'Addressee', 'Pronouns', 'Determiners', 'Owners') { foreach ($word in @($general[$key])) { if ($word) { [void] $small.Add("$word") } } }
    if ($general['OtherSide']) {
        foreach ($word in @($general['OtherSide']['Second'])) { if ($word) { [void] $small.Add("$word") } }
        foreach ($word in @($general['OtherSide']['Words'].Values)) { if ($word) { [void] $small.Add("$word") } }
    }
    [void] $small.Remove('i')
    $first = [regex]::Match($Text, '^[\p{L}]+')
    if ($first.Success -and $small.Contains((ConvertTo-LambekNormalizedText -Text $first.Value))) { $Text = $Text.Substring(0, 1).ToLowerInvariant() + $Text.Substring(1) }
    return $Text
}
