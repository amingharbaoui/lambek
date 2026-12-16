function Repair-LambekUnseenReading {
    param([object[]] $Readings, [object] $Model)

    # A word the tagger reads as its treebanks never saw it, when they saw it another way, is read the way they saw it
    # most (Select-LambekSeenReading): "rossi" read as a name, or as a verb never seen, is "rosso", what something is
    # like; "Kuehe" read as a name is the plural of "Kuh". A word written with a capital stays a name unless it is read
    # as a kind in the plural ("Kuehe"), as a name is not ("Max", "Rosa"). A pronoun is a word of few: one read as a
    # pronoun its treebanks never saw as one is read the same way, "animais" is the plural of "animal"; and one written
    # with a capital, that is no kind either, is a name ("Rex", read as a pronoun that asks)
    foreach ($reading in $Readings) {
        if ("$($reading.Upos)" -eq 'PRON' -and $Model.Seen("$($reading.Lemma)", 'PRON') -eq 0 -and "$($reading.Form)" -cmatch '^\p{L}') {
            $best = Select-LambekSeenReading -Form "$($reading.Form)" -Model $Model -Lemma "$($reading.Lemma)"
            if ($best) {
                $reading.Lemma = "$($best.Lemma)"
                $reading.Upos = "$($best.Upos)"
                $reading.Feats = "$($best.Feats)"
            }
            elseif ("$($reading.Form)" -cmatch '^\p{Lu}\p{Ll}') {
                $reading.Lemma = "$($reading.Form)"
                $reading.Upos = 'PROPN'
                $reading.Feats = ''
            }
            continue
        }
        if ("$($reading.Upos)" -notin 'NOUN', 'PROPN', 'ADJ', 'VERB') { continue }
        # (a name is written with a capital: one written small, "rossi", is read again even when a name like it was seen)
        $small = "$($reading.Form)" -cmatch '^\p{Ll}'
        if ($Model.Seen("$($reading.Lemma)", "$($reading.Upos)") -gt 0 -and -not ($small -and "$($reading.Upos)" -eq 'PROPN')) { continue }
        $best = Select-LambekSeenReading -Form "$($reading.Form)" -Model $Model -Lemma "$($reading.Lemma)"
        if (-not $best) { continue }
        $kinds = "$($best.Upos)" -eq 'NOUN' -and "|$($best.Feats)|" -match '\|Number=Plur\|'
        if ("$($reading.Upos)" -eq 'PROPN' -and -not $small -and -not $kinds) { continue }
        $reading.Lemma = "$($best.Lemma)"
        $reading.Upos = "$($best.Upos)"
        $reading.Feats = "$($best.Feats)"
    }
}
