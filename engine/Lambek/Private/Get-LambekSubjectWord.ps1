function Get-LambekSubjectWord {
    param([string] $Language, [string] $Side = 'Speaker')

    # The word the user says himself with as the one who does (or the one he speaks to, Side Addressee), as the
    # treebanks tag it: "yo", never "conmigo"; in a treebank that marks no case, "io", the first one tagged with none
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $null }
    $words = @((Get-LambekCategoryVocabulary -Language $Language).Data[$Side] | Where-Object { $_ })
    $tagged = { param($word, $test)
        $seen = $null
        $model.Tags.TryGetValue("$word".ToLowerInvariant(), [ref] $seen) -and @($seen | Where-Object { "$_" -like 'PRON|*' -and (& $test "|$_|") }).Count -gt 0
    }
    $me = @($words | Where-Object { & $tagged $_ { param($t) $t -match '\|Case=([\w,]*\b)?Nom\b' } })
    if ($me.Count -eq 0) { $me = @($words | Where-Object { & $tagged $_ { param($t) $t -notmatch '\|Case=' } }) }
    if ($me.Count -eq 0) { return $null }
    return "$($me[0])"
}
