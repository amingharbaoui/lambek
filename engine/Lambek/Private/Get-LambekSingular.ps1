function Get-LambekSingular {
    # (what comes before the verb, read with it for the verb to be read in its place: "zijn" after a name is "are")
    param([string] $Text, [string] $Language, [string] $Before)

    # (a word that says not before the verb, as the forms model reads it or as learned, is kept as it is, the verb after it said in
    # the singular: "non abbaiano" -> "non abbaia", "n'aboient pas" -> "n'aboie pas")
    $negation = [regex]::Match($Text, "^(?<word>\p{L}+)(?<cut>['\u2019])?(?<space>\s+)?(?=\p{L})")
    if ($negation.Success -and ($negation.Groups['cut'].Success -or $negation.Groups['space'].Success)) {
        $model = Get-LambekFormModel -Language $Language
        $said = $negation.Groups['word'].Value + $negation.Groups['cut'].Value
        $read = @()
        if ($model) { $read = @($model.Read([string[]] @($said))) }
        # (or the word learned for "not", General.Not, where the treebank does not mark it: "non", "nao")
        $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
        $not = @($(if ($dialogue -and $dialogue['General']) { @($dialogue['General']['Not']) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" } }))
        if (($read.Count -eq 1 -and "|$($read[0].Feats)|" -match '\|Polarity=Neg\|') -or (ConvertTo-LambekNormalizedText -Text $negation.Groups['word'].Value) -in $not) {
            $rest = $Text.Substring($negation.Length)
            $one = Get-LambekSingular -Text $rest -Language $Language -Before $Before
            if ($one -cne $rest) { return $Text.Substring(0, $negation.Length) + $one }
            return $Text
        }
    }
    # The first word of the predicate, a verb in the plural, said in the singular: "live" -> "lives", "habitent" -> "habite"
    $match = [regex]::Match($Text, '^\p{L}+')
    if (-not $match.Success) { return $Text }
    $verb = $match.Value
    $plain = ConvertTo-LambekNormalizedText -Text $verb
    $singular = $null
    if ($Language -eq 'en') {
        $irregular = @{ are = 'is'; were = 'was'; have = 'has'; do = 'does'; go = 'goes' }
        if ($irregular.ContainsKey($plain)) { $singular = $irregular[$plain] }
        elseif ($plain -match '(s|sh|ch|x|z|o)$') { $singular = "$($verb)es" }
        elseif ($plain -match '[^aeiou]y$') { $singular = $verb.Substring(0, $verb.Length - 1) + 'ies' }
        else { $singular = "$($verb)s" }
    }
    else {
        # The dictionary conjugates: the same verb, the same tense, third person singular
        $dictionary = Get-LambekDictionary -Language $Language
        if ($dictionary) {
            foreach ($lemma in @($dictionary.Lemmas($plain, $Language) | Where-Object { $_.Pos -eq 'v' -or $_.Pos -like 'aux*' })) {
                $tag = "$($lemma.Tag)"
                $mood = @('P', 'I', 'F', 'C', 'J', 'S', 'T' | Where-Object { $tag.Contains($_) } | Select-Object -First 1)
                $mood = $(if ($mood.Count -gt 0) { $mood[0] } else { $null })
                if (-not $mood -or $tag -notmatch '3p') { continue }
                $forms = @($dictionary.Forms($lemma.Lemma, $Language, $lemma.Pos, "$($mood)3s"))
                if ($forms.Count -gt 0) { $singular = $forms[0]; break }
            }
        }
    }
    # (or, read after what comes before it, the forms its treebanks wrote: the same lemma, the same features, but one)
    if (-not $singular -and $Before -and $Language -ne 'en') {
        $model = Get-LambekFormModel -Language $Language
        if ($model) {
            $reading = @(@($model.ReadText("$Before $Text".Trim())) | Where-Object { "$($_.Form)" -ieq $verb } | Select-Object -First 1)
            $reading = $(if ($reading.Count -gt 0) { $reading[0] } else { $null })
            $upos = $(if ($reading) { "$($reading.Upos)" } else { '' })
            $feats = $(if ($reading) { "$($reading.Feats)" } else { '' })
            $lemma = $(if ($reading) { "$($reading.Lemma)" } else { '' })
            # (read otherwise after a name the tagger never met, "Omar zijn" as "Omar's": the reading its treebanks saw
            # most for it as a verb of several, when there is one)
            if ($reading -and $upos -notin 'AUX', 'VERB') {
                $tags = $null
                if ($model.Tags.TryGetValue($verb.ToLowerInvariant(), [ref] $tags)) {
                    $verbal = @($tags | Where-Object { ("$_" -like 'AUX|*' -or "$_" -like 'VERB|*') -and "|$_|" -match '\|Number=Plur\|' } | Select-Object -First 1)
                    if ($verbal.Count -gt 0) {
                        $upos = $verbal[0].Substring(0, $verbal[0].IndexOf('|'))
                        $feats = $verbal[0].Substring($verbal[0].IndexOf('|') + 1)
                        $lemma = $model.LemmaFor($verb.ToLowerInvariant(), $verbal[0])
                    }
                }
            }
            if ($reading -and $upos -in 'AUX', 'VERB' -and $feats -match '(^|\|)Number=Plur(\||$)') {
                $said = @($model.Inflect("$lemma", "$upos", ($feats -replace 'Number=Plur', 'Number=Sing')))
                if ($said.Count -gt 0 -and $said[0]) { $singular = "$($said[0])" }
            }
        }
    }
    if (-not $singular) { return $Text }
    return $singular + $Text.Substring($verb.Length)
}
