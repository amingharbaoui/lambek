function Repair-LambekFromDictionary {
    param(
        [pscustomobject] $Current,
        [string] $Original,
        [string] $Language,
        [System.Collections.Generic.List[object]] $Corrections,
        [System.Collections.Generic.List[object]] $Proposals
    )

    $unplaced = @(Get-LambekUnplacedToken -Reading $Current | Where-Object { $_ -match '^\p{L}{3,}$' })
    if ($unplaced.Count -eq 0) { return $Current }
    $language = $Current.Request.Language
    $dictionary = Get-LambekDictionary -Language $language
    if (-not $dictionary) { return $Current }
    $lexicon = Get-LambekLexicon -Language $language
    $domain = Get-LambekDomainSense -Language $language
    # A sentence that names no folder, file or extension is read as it was written: a synonym is then only proposed
    # ("Guns N' Roses a remporte son premier prix" is no order to list files, whatever "remporter" may mean)
    $named = @($Current.Request.Entities | Where-Object { $_.Type -in 'path', 'filename', 'called', 'extension' }).Count -gt 0

    # The words to look up: phrases of three or two words the dictionary knows together, then single words
    $tokens = @($Current.Request.Tokens)
    $spans = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $tokens.Count; $i++) {
        if ($tokens[$i] -notin $unplaced) { continue }
        foreach ($size in 3, 2) {
            if ($i + $size -gt $tokens.Count) { continue }
            $words = [string[]] @($tokens[$i..($i + $size - 1)])
            if (@($words | Where-Object { $_ -notmatch '^\p{L}+$' }).Count -gt 0) { continue }
            if ($dictionary.Lemmas(($words -join '_'), $language).Count -gt 0) { $spans.Add($words) }
        }
        $spans.Add([string[]] @($tokens[$i]))
    }

    foreach ($words in $spans) {
        if (@($words | Where-Object { $_ -in @(Get-LambekUnplacedToken -Reading $Current) }).Count -eq 0) { continue }
        # Only the senses the words of an action agree on; the closest known words first (fewest links, most frequent senses)
        $related = @($dictionary.Related(($words -join '_'), $language, 'v', $lexicon.Vocabulary, $domain, 1) | Select-Object -First 4)
        foreach ($candidate in $related) {
            # The known word as the dictionary of forms writes it, with its accents
            $shown = @($dictionary.Lemmas($candidate.Word, $language) | Where-Object { $_.Pos -eq 'v' -and $_.Lemma -eq $candidate.Word } | ForEach-Object Shown | Select-Object -First 1)
            if ($shown.Count -eq 0) { $shown = @($candidate.Word) }
            $changed = Get-LambekCorrectedPhrase -Text $Current.Text -Words $words -With $shown[0]
            if ($changed -ceq $Current.Text) { continue }
            $reading = Test-LambekReading -Text $changed -Original $Original -Language $Language
            if (-not $reading.Grammar.IsSentence -or $reading.Defects -ge $Current.Defects) { continue }
            if (-not (Test-LambekSameEntity -Before $Current.Request -After $reading.Request)) { continue }

            $said = Get-LambekSurface -Text $Current.Text -Words $words
            $found = [pscustomobject]@{
                From     = $said
                To       = $shown[0]
                Distance = 0.0
                Sense    = 'dictionary'
                Relation = $candidate.Relation
                Hops     = $candidate.Hops
                Synset   = $candidate.Synset
                Lemma    = $candidate.From
                Word     = $words -join ' '
                Text     = $changed
            }

            # A synonym, or a form of a known word, is that word. A meaning next to it is only proposed:
            # the user says yes before anything is read that way, when the senses are frequent enough to ask
            # and only when the word can only lead to reading: a synonym of a change is asked first ("withdraw" is not always "remove")
            # (a synonym only by the most frequent sense of the word: "appeler" means "enumerer" in its seventh sense of
            # thirty-six, and "appelle rapport.txt bilan.txt" is no order to list files)
            $main = $candidate.Relation -eq 'form' -or @($dictionary.Senses($candidate.From, $language, 'v'))[0] -eq $candidate.Synset
            if ($main -and ($candidate.Relation -eq 'form' -or ($named -and $candidate.Relation -eq 'synonym')) -and (Get-LambekVerbRisk -Word $candidate.Word -Lexicon $lexicon) -eq 'low') {
                $Corrections.Add($found)
                $Current = $reading
            }
            # (and only proposed in a sentence that names a folder, a file or an extension: "joue ma playlist de
            # musique de fete" names none, and "jouer" is no "creer" to ask about)
            elseif ($named -and ($candidate.Relation -in 'form', 'synonym' -or $candidate.Rank -le 3) -and $Proposals.Count -eq 0) {
                $Proposals.Add($found)
            }
            break
        }
    }
    return $Current
}
