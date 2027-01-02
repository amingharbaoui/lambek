function Split-LambekInside {
    # "cree un dossier test avec un fichier dedans nomme automation.md dans le dossier Desktop": a folder and a file in
    # it, in one sentence. Read as its two steps, the folder then the file in it: one verb that creates, the noun of a
    # folder with its name, then the noun of a file with its name, no "and" between them, and one place, the folder's.
    # With an "and" ("un dossier test et un fichier a.md sur le bureau"), they are two things side by side in that place
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    $request = ConvertTo-LambekRequest -Text $Text
    $language = $request.Language
    $nouns = Get-LambekNamingNoun -Language $language
    $tokens = @($request.Tokens)
    $words = @($request.Words)
    if ($nouns.Count -eq 0 -or $words.Count -lt 5 -or $words.Count -ne $tokens.Count) { return }
    $creates = @($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { @($_.Parameters | Where-Object { $_['Names'] }).Count -gt 0 } | ForEach-Object { $_.Verbs })
    if ($words[0] -notin $creates) { return }

    $first = -1
    $second = -1
    $names = @{}
    $place = -1
    $seen = 0
    $values = @($request.Entities)
    for ($i = 0; $i -lt $words.Count; $i++) {
        if ($nouns.ContainsKey($words[$i])) {
            if ($first -lt 0) { $first = $i; continue }
            if ($second -lt 0) { $second = $i; continue }
            return
        }
        if ($words[$i] -notmatch '^_(?<type>[a-z]+)_$') { continue }
        if ($seen -ge $values.Count) { return }
        $value = $values[$seen]
        $seen++
        if ($value.Type -eq 'path') { if ($place -ge 0) { return }; $place = $i; $where = "$($value.Value)" }
        elseif ($value.Type -in 'called', 'filename', 'quoted') {
            $owner = $(if ($second -ge 0) { 'second' } elseif ($first -ge 0) { 'first' } else { return })
            if ($names.ContainsKey($owner)) { return }
            $names[$owner] = "$($value.Value)"
        }
        else { return }
    }
    if ($first -lt 0 -or $second -lt 0 -or $place -lt 0 -or $names.Count -ne 2) { return }
    $joins = @(foreach ($pack in $script:Packs.Values) { if ($pack.Words.ContainsKey($language)) { foreach ($word in $pack.Words[$language].Keys) { if (@($pack.Words[$language][$word]) -ccontains 'o^r o o^l') { $word } } } })
    $beside = @($words[$first..$second] | Where-Object { $_ -in $joins }).Count -gt 0
    if (-not $beside -and ($nouns[$words[$first]] -ne 'Directory' -or $nouns[$words[$second]] -ne 'File')) { return }
    $places = Get-LambekPlaceWord -Language $language
    $in = @($tokens[0..$place] | Where-Object { $_ -in $places }) | Select-Object -Last 1
    if (-not $in) { return }

    "$($tokens[0]) $($tokens[$first]) `"$($names['first'])`" $in `"$where`""
    "$($tokens[0]) $($tokens[$second]) `"$($names['second'])`" $in `"$(if ($beside) { $where } else { [IO.Path]::Combine($where, $names['first']) })`""
}
