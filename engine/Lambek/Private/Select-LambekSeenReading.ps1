function Select-LambekSeenReading {
    param([string] $Form, [object] $Model, [string] $Lemma = '')

    # The way a word may be read as a kind or as what something is like that its treebanks saw most (its lemma seen as
    # that part of speech), of the readings the forms model guesses. When the lemma it was read with is one the
    # sentences of the language never write, and the dictionary the language learned its words from gives the word a
    # lemma they write, one of those first: "tristi" is of "triste", not "tristo", seen once by a treebank but never
    # written in the sentences of the language, nor "trista", a guess; "gatta", written, stays as it was read. Nothing
    # when none was seen and the dictionary gives none
    $candidates = [System.Collections.Generic.List[object]]::new()
    foreach ($other in @($Model.Analyze($Form))) {
        if ("$($other.Upos)" -in 'NOUN', 'ADJ') { $candidates.Add([pscustomobject]@{ Upos = "$($other.Upos)"; Lemma = "$($other.Lemma)"; Feats = "$($other.Feats)"; Written = $false }) }
    }
    $entries = $null
    $own = $null
    $guessed = $Model.Lexicon -and -not ($Lemma -and $Model.Lexicon.TryGet($Lemma, [ref] $own))
    if ($guessed -and $Model.Lexicon.TryGet($Form, [ref] $entries)) {
        foreach ($entry in @($entries)) {
            if ("$($entry.Upos)" -notin 'NOUN', 'ADJ' -or -not $Model.Lexicon.TryGet("$($entry.Lemma)", [ref] $own)) { continue }
            $candidates.Add([pscustomobject]@{ Upos = "$($entry.Upos)"; Lemma = "$($entry.Lemma)"; Feats = "$($entry.Feats)"; Written = $true })
        }
    }
    $written = @($candidates | Where-Object Written)
    if ($written.Count -gt 0) {
        return @($written | Sort-Object -Stable { -$Model.Seen($_.Lemma, $_.Upos) }, { -@("$($_.Feats)" -split '\|' | Where-Object { $_ -and $_ -ne '_' }).Count })[0]
    }
    $best = $null
    $most = 0
    foreach ($other in $candidates) {
        $count = $Model.Seen($other.Lemma, $other.Upos)
        if ($count -gt $most) { $best = $other; $most = $count }
    }
    return $best
}
