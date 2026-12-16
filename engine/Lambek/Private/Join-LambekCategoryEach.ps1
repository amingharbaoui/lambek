function Join-LambekCategoryEach {
    param([string[]] $Replies, [object[]] $Each)

    # The answers asked of each one of a group, said once when they say the same of each ("Oui : Rex et Max
    # aboient.", with every reason once), one after the other otherwise
    $first = @(for ($k = 0; $k -lt $Replies.Count; $k++) {
            $lines = @("$($Replies[$k])" -split "`n")
            $name = [regex]::Escape("$($Each[$k].Member)")
            if ($lines[0] -notmatch "(?<![\p{L}])$name(?![\p{L}])") { '' } else { [regex]::Replace($lines[0], "(?<![\p{L}])$name(?![\p{L}])", "`u{1}", 1) }
        })
    if (@($first | Select-Object -Unique).Count -ne 1 -or -not $first[0]) { return ($Replies -join "`n") }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add($first[0].Replace("`u{1}", "$($Each[0].Together)"))
    # (only where what follows the group is the question's own word, said of several as it was asked: "Rex et Max
    # aboient"; one the answer puts of its own, "Rex and Max does bark", is said of each, "Yes: Rex does bark.")
    $before = @(($first[0].Substring(0, $first[0].IndexOf([char] 1)) + "$($Each[0].Together)") -split '\s+' | Where-Object { $_ })
    $words = @($lines[0] -split '\s+' | Where-Object { $_ })
    # (the words asked: after the one named, each part of a word joined with "-", "aboient-ils"; before it, whole, so
    # that "est-ce que Rex sont des chiens" does not ask "est")
    $askedText = "$($Each[0].Text)"
    $named = [regex]::Match($askedText, "(?<![\p{L}])$([regex]::Escape("$($Each[0].Member)"))(?![\p{L}])")
    $opening = ''
    if ($named.Success) { $opening = $askedText.Substring(0, $named.Index); $askedText = $askedText.Substring($named.Index + $named.Length) }
    $asked = @(@($opening -split '\s+') + @($askedText -split '[\s-]+') | Where-Object { $_ } | ForEach-Object { $_.ToLowerInvariant() })
    if ($before.Count -ge $words.Count) { return ($Replies -join "`n") }
    $next = ($words[$before.Count] -replace '[\p{P}-[''\-]]+$', '').ToLowerInvariant()
    if ($next -notin $asked) { return ($Replies -join "`n") }
    foreach ($reply in $Replies) { foreach ($line in @("$reply" -split "`n" | Select-Object -Skip 1)) { if (-not $lines.Contains($line)) { $lines.Add($line) } } }
    return ($lines -join "`n")
}
