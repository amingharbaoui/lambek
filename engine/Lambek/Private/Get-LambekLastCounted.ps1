function Get-LambekLastCounted {
    param([string] $Language)

    # The thing counted in the last thing told with a number, in this conversation and then before it: "chats" in "j'ai 3 chats"
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    if (-not $dialogue -or -not $dialogue['General']) { return $null }
    $general = $dialogue['General']
    $ones = (@($general['One']) | Where-Object { $_ } | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $here = @((Get-LambekTold).ToArray())
    $before = @((Get-LambekToldJournal).ToArray())
    foreach ($facts in @(, $here) + @(, $before)) {
        for ($i = $facts.Count - 1; $i -ge 0; $i--) {
            $fact = $facts[$i]
            if ("$($fact.Language)" -ne $Language) { continue }
            if ($fact.PSObject.Properties['Values'] -and $fact.Values) { $roles = $fact.Values } else { $roles = $fact.Parameters }
            if (-not $roles) { continue }
            foreach ($name in @($roles.Keys)) {
                $value = "$([LambekNumberWords]::Digitize((Format-LambekValue -Value $roles[$name]), $Language))"
                if ($ones) { $value = [regex]::Replace($value, "(?i)^(?:$ones)\s+", '1 ') }
                $match = [regex]::Match($value, '^\s*\d+(?:[.,]\d+)?\s+(?<noun>\p{L}[\p{L}\s-]*)$')
                if ($match.Success) { return $match.Groups['noun'].Value.Trim() }
            }
        }
    }
    return $null
}
