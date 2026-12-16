function ConvertTo-LambekCategoryOne {
    param(
        [string] $Text,
        [string] $Language,
        # The sentence it is said in, read whole: a word alone may be read wrong ("Pferde")
        [string] $Sentence = '',
        # The kind it was read as where it was asked ("hund"): the noun said for one must be of that kind
        [string] $Kind = ''
    )

    # A kind said in the plural ("des chiens", "dogs", "Hunde", "cani", "unos perros"), said of one: "un chien", "a
    # dog", "ein Hund", "un cane", "un perro". Only a noun alone, with or without its article; nothing when it is not in
    # the plural, or when its form for one, or the article said before it, is not known. The language's own article
    # for one and the noun's dictionary give it where they are known (French, English); else the forms model of the
    # language: the noun for one (its lemma, when the treebanks read that as one, else its form for one, its gender and
    # its case), and the article it reads before that noun as one of a kind (Definite=Ind), in the form for its gender,
    # its case and one
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $words = @($Text.Trim() -split '\s+' | Where-Object { $_ })
    if ($words.Count -lt 1 -or $words.Count -gt 2) { return $null }
    $model = Get-LambekFormModel -Language $Language
    # (the words as read in the sentence, where it is said; else alone)
    $read = @()
    $copula = $null
    if ($model -and $Sentence) {
        $all = @($Sentence.Trim() -split '\s+' | Where-Object { $_ } | ForEach-Object { $_ -replace '[.,;:!?]+$', '' })
        for ($at = $all.Count - $words.Count; $at -ge 0; $at--) {
            if ((@($all[$at..($at + $words.Count - 1)]) -join ' ') -ceq ($words -join ' ')) {
                $whole = @($model.Read([string[]] $all))
                if ($whole.Count -eq $all.Count) {
                    $read = @($whole[$at..($at + $words.Count - 1)])
                    if ($at -gt 0 -and "$($whole[$at - 1].Upos)" -in 'AUX', 'VERB') { $copula = $whole[$at - 1] }
                }
                break
            }
        }
    }
    if ($model -and $read.Count -ne $words.Count) { $read = @($model.Read([string[]] $words)) }
    $indefinite = $data['Indefinite']
    if ($indefinite -and "$($indefinite['m'])") {
        $plural = @($data['PluralArticles'] | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
        $many = $false
        if ($words.Count -eq 2) { $many = (ConvertTo-LambekNormalizedText -Text $words[0]) -in $plural }
        elseif ($read.Count -eq 1) { $many = "$($read[0].Upos)" -in 'NOUN', 'ADJ' -and "|$($read[0].Feats)|" -match '\|Number=Plur\|' }
        # (or as the dictionary gives it, when the tagger reads it otherwise: "jaunes")
        $book = Get-LambekDictionary -Language $Language
        if (-not $many -and $words.Count -eq 1 -and $book) {
            $many = @(@($book.Lemmas((ConvertTo-LambekNormalizedText -Text $words[0]), $Language)) | Where-Object { $_.Pos -in 'a', 'n' -and "$($_.Tag)" -match 'p$' }).Count -gt 0
        }
        if (-not $many) { return $null }
        # (said with no article, a noun only when its dictionary gives it as no adjective; else what it is like, for
        # one: "noirs" is "noir")
        $noun = $(if ($words.Count -eq 2) { $true } else { $null })
        $said = ConvertTo-LambekCategorySingular -Text $words[-1] -Language $Language -Noun $noun
        if ($said -and (ConvertTo-LambekNormalizedText -Text $said) -eq (ConvertTo-LambekNormalizedText -Text $words[-1])) { $said = $null }
        # (what it is like keeps its gender: "gentilles" is "gentille"; one the same for both, "rouges", is "rouge")
        $dictionary = Get-LambekDictionary -Language $Language
        if (-not $said -and $words.Count -eq 1 -and $dictionary) {
            $entry = @($dictionary.Lemmas((ConvertTo-LambekNormalizedText -Text $words[-1]), $Language) | Where-Object { $_.Pos -eq 'a' -and "$($_.Tag)" -eq 'p' } | Select-Object -First 1)
            if ($entry.Count -eq 1) { $said = @($dictionary.Forms("$($entry[0].Lemma)", $Language, 'a', 's'))[0] }
        }
        if ($said -and $said -notmatch '\s' -and $dictionary) {
            $entry = @($dictionary.Lemmas((ConvertTo-LambekNormalizedText -Text $words[-1]), $Language) | Where-Object { $_.Pos -eq 'a' -and "$($_.Tag)" -match '^[mf]p' } | Select-Object -First 1)
            if ($entry.Count -eq 1) {
                $forms = @($dictionary.Forms("$($entry[0].Lemma)", $Language, 'a', "$("$($entry[0].Tag)".Substring(0, 1))s"))
                if ($forms.Count -gt 0) { $said = "$($forms[0])" }
            }
        }
        if (-not $said -or (ConvertTo-LambekNormalizedText -Text $said) -eq (ConvertTo-LambekNormalizedText -Text $words[-1])) { return $null }
        return $said
    }
    if (-not $model -or $read.Count -ne $words.Count) { return $null }
    $at = $words.Count - 1
    # (with its article, the article says it: one of many, "unos perros", "dei cani"; "un cane" is one)
    if ($words.Count -eq 2 -and ("$($read[0].Upos)" -ne 'DET' -or "|$($read[0].Feats)|" -notmatch '\|Number=Plur\|')) { return $null }
    # (the noun read in the sentence and alone, as a tagger may read a word said after a verb for one as one itself:
    # in the plural when either reads it so, or when its form is not its lemma, a noun for one)
    $alone = @($model.Read([string[]] @($words[$at])))
    # (said alone, with no article: a kind or what something is like, as its treebanks read it after the verb said of
    # many, "sono cani", "sono neri", unless they saw its lemma the other way more often: "pretos" is read as a noun
    # there, but "preto" was seen more often as what something is like, so it is "preto"; "gatos" is "um gato")
    if ($words.Count -eq 1) {
        if (-not $copula) { return $null }
        $many = @($model.Inflect("$($copula.Lemma)", 'AUX', 'Mood=Ind|Number=Plur|Tense=Pres|VerbForm=Fin') | Where-Object { $_ })
        if ($many.Count -eq 0) { return $null }
        $plural = @($model.Read([string[]] @("$($many[0])", $words[0])))
        Repair-LambekUnseenReading -Readings $plural -Model $model
        if ($plural.Count -ne 2 -or "|$($plural[1].Feats)|" -notmatch '\|Number=Plur\|' -or "$($plural[1].Upos)" -notin 'NOUN', 'ADJ') { return $null }
        $taken = $plural[1]
        # (of the ways the word may be read in the plural, a kind or what something is like, the one whose lemma the
        # treebanks saw most, when they saw the one the tagger reads it as less: "vacas" read as of "vaco", never seen,
        # is of "vaca")
        $best = $null
        $most = $model.Seen("$($taken.Lemma)", "$($taken.Upos)")
        foreach ($other in @($model.Analyze($words[0]))) {
            if ("$($other.Upos)" -notin 'NOUN', 'ADJ' -or "|$($other.Feats)|" -notmatch '\|Number=Plur\|') { continue }
            # (of the kind it was read as where it was asked, when that is known: "gatas" is of "gata", not "gato")
            if ($Kind -and (ConvertTo-LambekNormalizedText -Text "$($other.Lemma)") -ne (ConvertTo-LambekNormalizedText -Text $Kind)) { continue }
            $count = $model.Seen("$($other.Lemma)", "$($other.Upos)")
            if ($count -gt $most) { $best = $other; $most = $count }
        }
        if ($best) { $taken = [pscustomobject]@{ Upos = "$($best.Upos)"; Lemma = "$($best.Lemma)"; Feats = "$($best.Feats)" } }
        # (and the dictionary the language learned its words from, over guesses: read with a lemma the sentences of the
        # language never write, when it gives the word as the plural of a kind or of what something is like, of a lemma
        # they write, it is of that lemma, "tristi" of "triste", not of "tristo", never written, nor of "trista", a
        # guess; the one the treebanks saw most when it gives several)
        $entries = $null
        $own = $null
        if ($model.Lexicon -and -not $model.Lexicon.TryGet("$($taken.Lemma)", [ref] $own) -and $model.Lexicon.TryGet($words[0], [ref] $entries)) {
            $given = @($entries | Where-Object {
                    "$($_.Upos)" -in 'NOUN', 'ADJ' -and "|$($_.Feats)|" -match '\|Number=Plur\|' -and
                    (-not $Kind -or (ConvertTo-LambekNormalizedText -Text "$($_.Lemma)") -eq (ConvertTo-LambekNormalizedText -Text $Kind))
                } | Where-Object { $lemmaEntries = $null; $model.Lexicon.TryGet("$($_.Lemma)", [ref] $lemmaEntries) })
            $same = @($given | Where-Object { "$($_.Upos)" -eq "$($taken.Upos)" -and (ConvertTo-LambekNormalizedText -Text "$($_.Lemma)") -eq (ConvertTo-LambekNormalizedText -Text "$($taken.Lemma)") })
            if ($given.Count -gt 0 -and $same.Count -eq 0) {
                $pick = @($given | Sort-Object -Stable { -$model.Seen("$($_.Lemma)", "$($_.Upos)") })[0]
                $taken = [pscustomobject]@{ Upos = "$($pick.Upos)"; Lemma = "$($pick.Lemma)"; Feats = "$($pick.Feats)" }
            }
        }
        if ($Kind -and (ConvertTo-LambekNormalizedText -Text "$($taken.Lemma)") -ne (ConvertTo-LambekNormalizedText -Text $Kind)) { return $null }
        $asNoun = $model.Seen("$($taken.Lemma)", 'NOUN')
        $asAdjective = $model.Seen("$($taken.Lemma)", 'ADJ')
        $adjective = $(if ("$($taken.Upos)" -eq 'ADJ') { $asNoun -le $asAdjective } else { $asAdjective -gt $asNoun })
        if ($adjective) {
            $wanted = @(@("$($taken.Feats)" -split '\|' | Where-Object { $_ -match '^Gender=' }) + @('Number=Sing'))
            $forms = @($model.Inflect("$($taken.Lemma)", 'ADJ', (($wanted | Sort-Object) -join '|')) | Where-Object { $_ })
            if ($forms.Count -eq 0 -or "$($forms[0])".ToLowerInvariant() -eq $words[0].ToLowerInvariant()) { return $null }
            return "$($forms[0])"
        }
        if ("$($taken.Upos)" -eq 'ADJ') { $taken = [pscustomobject]@{ Upos = 'NOUN'; Lemma = $taken.Lemma; Feats = $taken.Feats } }
        $read = @($taken)
        # (the word read alone only says more of the same noun: "Ziegen" read alone as a noun for one of its own is no
        # other lemma of "Ziege")
        $alone = @($alone | Where-Object { (ConvertTo-LambekNormalizedText -Text "$($_.Lemma)") -eq (ConvertTo-LambekNormalizedText -Text "$($taken.Lemma)") })
    }
    $readings = @(@($read[$at]) + @(if ($alone.Count -eq 1) { $alone[0] }) | Where-Object { "$($_.Upos)" -eq 'NOUN' })
    if ($readings.Count -eq 0) { return $null }
    $lemma = "$($readings[-1].Lemma)"
    if ($Kind -and (ConvertTo-LambekNormalizedText -Text $lemma) -ne (ConvertTo-LambekNormalizedText -Text $Kind)) { return $null }
    $base = @($model.Read([string[]] @($lemma)))
    # (a noun alone, capitalized as some languages write every noun, may be read as a name)
    $baseNoun = $lemma -and $base.Count -eq 1 -and "$($base[0].Upos)" -in 'NOUN', 'PROPN' -and "|$($base[0].Feats)|" -notmatch '\|Number=Plur\|' -and "$($base[0].Lemma)" -ceq $lemma
    $many = @($readings | Where-Object { "|$($_.Feats)|" -match '\|Number=Plur\|' }).Count -gt 0
    if (-not $many -and $baseNoun -and $lemma.ToLowerInvariant() -ne $words[$at].ToLowerInvariant()) {
        $aloneOne = $alone.Count -eq 1 -and "$($alone[0].Upos)" -eq 'NOUN' -and "|$($alone[0].Feats)|" -match '\|Number=Sing\|'
        $pluralForm = @($model.Inflect($lemma, 'NOUN', 'Number=Plur') | Where-Object { "$_".ToLowerInvariant() -eq $words[$at].ToLowerInvariant() }).Count -gt 0
        $many = -not $aloneOne -and $pluralForm
    }
    if (-not $many) { return $null }
    # (the noun for one: its lemma when that is read as one noun of the same lemma, else its form for one; its gender
    # the one most of these readings give)
    $votes = @(@(if ($baseNoun) { $base[0] }) + $readings | ForEach-Object { if ("|$($_.Feats)|" -match '\|Gender=(\w+)\|') { $Matches[1] } })
    # (the gender the lexicon of the language gives the noun, when it gives one: "Kuehe" is of "Kuh", feminine, which a
    # tagger may read otherwise)
    $given = @(@($model.Analyze($words[$at])) | Where-Object { "$($_.Upos)" -eq 'NOUN' -and (ConvertTo-LambekNormalizedText -Text "$($_.Lemma)") -eq (ConvertTo-LambekNormalizedText -Text $lemma) } |
            ForEach-Object { if ("|$($_.Feats)|" -match '\|Gender=(\w+)\|') { $Matches[1] } })
    if ($given.Count -gt 0) { $votes = $given }
    # (and above all the gender the dictionary of the language gives it, from Wiktionary: "Hasen" is of "Hase", masculine)
    $dictionary = Get-LambekDictionary -Language $Language
    if ($dictionary) {
        $written = @(@($dictionary.Lemmas((ConvertTo-LambekNormalizedText -Text $words[$at]), $Language)) | Where-Object { $_.Pos -eq 'n' -and (ConvertTo-LambekNormalizedText -Text "$($_.Lemma)") -eq (ConvertTo-LambekNormalizedText -Text $lemma) } |
                ForEach-Object { switch -Regex ("$($_.Tag)") { '(^|\.)MASC(\.|$)' { 'Masc' } '(^|\.)FEM(\.|$)' { 'Fem' } '(^|\.)NEUT(\.|$)' { 'Neut' } } })
        if ($written.Count -gt 0) { $votes = $written }
    }
    $gender = $(if ($votes.Count -gt 0) { @($votes | Group-Object | Sort-Object { -$_.Count }, { [array]::IndexOf($votes, $_.Name) })[0].Name } else { '' })
    $case = $(if ("|$($read[$at].Feats)|" -match '\|Case=(\w+)\|') { $Matches[1] } else { '' })
    $single = $(if ($baseNoun) { $lemma } else { $null })
    if (-not $single) {
        $wanted = @(@(if ($gender) { "Gender=$gender" }) + @(if ($case) { "Case=$case" }) + @('Number=Sing'))
        $forms = @($model.Inflect($lemma, 'NOUN', (($wanted | Sort-Object) -join '|')) | Where-Object { $_ })
        if ($forms.Count -eq 0) { return $null }
        $single = "$($forms[0])"
    }
    if ($words[$at] -cmatch '^\p{Lu}') { $single = $single.Substring(0, 1).ToUpperInvariant() + $single.Substring(1) }
    # (the article of one of a kind: one the language reads so before the noun, said in the form for its gender, its
    # case and one, the form the treebanks saw most; as it is when they saw no other form of it)
    $known = @($data['Articles'] | Where-Object { $_ } | ForEach-Object { "$_".ToLowerInvariant() } | Sort-Object -Unique)
    $best = $null
    foreach ($article in $known) {
        $pair = @($model.Read([string[]] @($article, $single)))
        if ($pair.Count -ne 2 -or "$($pair[0].Upos)" -ne 'DET' -or "|$($pair[0].Feats)|" -notmatch '\|Definite=Ind\|' -or "|$($pair[0].Feats)|" -match '\|Number=Plur\|') { continue }
        $wanted = @('Definite=Ind', 'Number=Sing', 'PronType=Art') + @(if ($gender) { "Gender=$gender" }) + @(if ($case) { "Case=$case" })
        $said = @($model.Inflect("$($pair[0].Lemma)", 'DET', (($wanted | Sort-Object) -join '|')) | Where-Object { "$_".ToLowerInvariant() -in $known })
        if ($said.Count -gt 0) { $best = "$($said[0])".ToLowerInvariant(); break }
        if (-not ($gender -and "|$($pair[0].Feats)|" -match '\|Gender=(\w+)\|' -and $Matches[1] -ne $gender)) { $best = $article; break }
    }
    if (-not $best) { return $null }
    return "$best $single"
}
