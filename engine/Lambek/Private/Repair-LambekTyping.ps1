function Repair-LambekTyping {
    # What was typed fast, read as it was meant before anything else reads the message:
    #   the shorthand of chats ("slt", "cmt", "thx"), as the language file writes it in full;
    #   a word written in small letters that no dictionary knows, in no language Lambek reads, and that is one typing
    #   slip from exactly one form it knows ("capitalle": capitale);
    #   such a word one slip from several forms, read in its sentence: the form of the likeliest reading of the whole
    #   sentence (Viterbi over the model of how the language sounds, the words Lambek is spoken with first), when that
    #   reading is far likelier than any with another form there ("suprime les .tmp dahs C:\Temp": dans).
    # A word with a capital may be a name ("Pingu" is not "ping"), and is never changed; nor are paths, file names,
    # extensions, numbers, words joined by an apostrophe or a hyphen, and every word Lambek or a dictionary knows.
    # When the forms stay as likely, nothing is changed: Lambek does not choose for the user. What was changed is
    # returned with the text, to be said
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [string] $Language
    )

    $changes = [System.Collections.Generic.List[object]]::new()
    $doubtful = [System.Collections.Generic.List[object]]::new()
    $shift = [ref] 0
    $none = [pscustomobject]@{ Text = $Text; Changes = @() }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $none }
    if (-not $Language) { $Language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) }
    if ($Language -notin (Get-LambekAvailableLanguage)) { return $none }
    $lexicon = Get-LambekLexicon -Language $Language
    $shorthand = $lexicon.Shorthand
    $dictionary = Get-LambekDictionary -Language $Language
    # (a word of another language is no slip: "combien" is not "combine" when the language was not told)
    # (nor one of a language something was told in here: "ladra" after "todos los perros ladran")
    $spoken = @(if ($script:Told) { foreach ($said in $script:Told) { if ($said.PSObject.Properties['Language'] -and $said.Language) { "$($said.Language)" } } })
    $others = @(@($Language, 'fr', 'en') + $spoken | Where-Object { $_ -in (Get-LambekAvailableLanguage) } | Select-Object -Unique)

    # A space missed or typed in the wrong place, put back before each word is read
    $Text = Repair-LambekSpacing -Text $Text -Language $Language -Others $others -Changes $changes
    $none = [pscustomobject]@{ Text = $Text; Changes = $changes.ToArray() }

    # Where the text quotes something (a name to give, a phrase to find): each letter there
    $quoted = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($span in [regex]::Matches($Text, '"[^"]*"|\u00AB[^\u00BB]*\u00BB|\u201C[^\u201D]*\u201D')) {
        for ($i = $span.Index; $i -lt $span.Index + $span.Length; $i++) { [void] $quoted.Add($i) }
    }

    # Where a pack reads a name ("le service procps", "the nginx process"): a name is never a slip
    $named = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($pack in $script:Packs.Values) {
        foreach ($rule in @($pack.Entities | Where-Object { $_.Kind -eq 'text' })) {
            foreach ($span in [regex]::Matches($Text, $rule.Pattern)) {
                $value = $span.Groups['v']
                if ($value.Success) { [void] $named.Add($value.Index) }
            }
        }
    }

    # A word on its own: letters only, nothing of a path, a file name, an extension, an elision or a compound around it
    $pattern = "(?<![\p{L}\p{N}_\\/:.'\u2019-])\p{L}+(?![\p{L}\p{N}_\\/:'\u2019-])(?!\.\p{L})"
    $repaired = [regex]::Replace($Text, $pattern, {
            param($match)
            $word = $match.Value
            $lower = $word.ToLowerInvariant()
            $plain = ConvertTo-LambekNormalizedText -Text $lower

            # Shorthand, whatever its length
            if ($shorthand -and $shorthand.Contains($plain)) {
                $with = [string] $shorthand[$plain]
                if ($word -cmatch '^\p{Lu}') { $with = $with.Substring(0, 1).ToUpperInvariant() + $with.Substring(1) }
                $changes.Add([pscustomobject]@{ From = $word; To = $with; Sense = 'shorthand' })
                $shift.Value += $with.Length - $word.Length
                return $with
            }

            if ($named.Contains($match.Index)) { return $word }

            # A slip in a word: long enough to be one, known to nobody. A word with a capital may be a name: it is only
            # read again below, and never changed into a word that is no name, except the first word of a sentence
            if (-not $dictionary -or $word.Length -lt 4) { return $word }
            $capital = $word -cmatch '\p{Lu}'
            # (nothing in capitals only, "JPEG", and nothing quoted: what is quoted is said as it is)
            if ($capital -and ($word -cnotmatch '\p{Ll}' -or $quoted.Contains($match.Index))) { return $word }
            foreach ($other in $others) {
                $known = Get-LambekLexicon -Language $other
                if ($known.StopWords.Contains($plain) -or $known.Vocabulary.Contains($plain) -or $known.BaseForms.ContainsKey($plain) -or $known.TalkWords.Contains($plain)) { return $word }
                if ($known.Negations -contains $plain -or $known.Exclusions -contains $plain) { return $word }
                # (nor is a frequent word of the language, which a dictionary of meanings may not have: "when")
                $heardOften = Get-LambekFluency -Language $other
                if ($heardOften -and $heardOften.Knows($lower)) { return $word }
                $words = Get-LambekDictionary -Language $other
                if ($words -and @($words.Lemmas($lower, $other)).Count -gt 0) { return $word }
                # (nor a word of the dictionary the language learned its words from: "ladra" of "ladrar"; nor a form its
                # treebanks have: "quienes", never "quieres")
                $forms = Get-LambekFormModel -Language $other
                if ($forms -and $forms.Lexicon -and $forms.Lexicon.Forms.ContainsKey($lower)) { return $word }
                if ($forms -and $forms.Tags.ContainsKey($lower)) { return $word }
                # (nor a word the language was learned to talk with: "noch" of "noch ... noch")
                if ((Get-LambekDialogueWord -Language $other).Contains($plain)) { return $word }
            }
            # (nor a word of the dictionary or the forms model of any other language Lambek reads, whichever the message
            # was read in first: "mejor" is no slip of "major")
            foreach ($other in @(Get-LambekAvailableLanguage | Where-Object { $_ -notin $others })) {
                $words = Get-LambekDictionary -Language $other
                if ($words -and @($words.Lemmas($lower, $other)).Count -gt 0) { return $word }
                $forms = Get-LambekFormModel -Language $other
                if ($forms -and $forms.Lexicon -and $forms.Lexicon.Forms.ContainsKey($lower)) { return $word }
                if ($forms -and $forms.Tags.ContainsKey($lower)) { return $word }
            }
            if ($capital) { return (Repair-LambekCapital -Word $word -Index $match.Index -Text $Text -Language $Language -Lexicon $lexicon -Changes $changes -Shift $shift) }
            $near = @($dictionary.Near($lower, $Language, 1))
            # (one form of the dictionary, and no word Lambek is spoken with or the language says often one slip away
            # too: "whhat" is "what" before it is "wheat", which the sentence then decides)
            $rival = @()
            if ($near.Count -eq 1) { $rival = @(Get-LambekSlipForm -Word $lower -Language $Language -Lexicon $lexicon -Dictionary $dictionary | Where-Object { $_.Prior -eq 0.0 -and $_.Form -ne $near[0] }) }
            if ($near.Count -eq 1 -and $rival.Count -eq 0) {
                $changes.Add([pscustomobject]@{ From = $word; To = $near[0]; Sense = 'spelling' })
                $shift.Value += $near[0].Length - $word.Length
                return $near[0]
            }
            # Several forms (or none in the dictionary, but a small word of the language): read in the sentence after
            # (a word of any language Lambek has a dictionary of may be meant as it is: "suprime" is Spanish)
            foreach ($other in @(Get-LambekAvailableLanguage)) {
                $words = Get-LambekDictionary -Language $other
                if ($words -and @($words.Lemmas($lower, $other)).Count -gt 0) { return $word }
                # (nor a word of the dictionary the language learned its words from: "ladra" of "ladrar")
                $forms = Get-LambekFormModel -Language $other
                if ($forms -and $forms.Lexicon -and $forms.Lexicon.Forms.ContainsKey($lower)) { return $word }
            }
            $forms = @(Get-LambekSlipForm -Word $lower -Language $Language -Lexicon $lexicon -Dictionary $dictionary)
            if ($forms.Count -ge 2 -or ($forms.Count -eq 1 -and $near.Count -eq 0)) {
                $doubtful.Add([pscustomobject]@{ Start = $match.Index + $shift.Value; Word = $word; Forms = $forms })
            }
            return $word
        })

    # The doubtful words read in their sentence: the form of the likeliest reading, when it is far likelier
    if ($doubtful.Count -gt 0) {
        $model = Get-LambekFluency -Language $Language
        if ($model) {
            # (the word as it was typed is one of the readings: a word no dictionary has may still be meant, "parce qu'")
            $words = @($doubtful | ForEach-Object { , [string[]] @(@($_.Word.ToLowerInvariant()) + @($_.Forms | ForEach-Object Form)) })
            $priors = @($doubtful | ForEach-Object { , [double[]] @(@(0.0) + @($_.Forms | ForEach-Object Prior)) })
            # A word the model reads as its kind ("a noun") is one of thousands of that kind: how often it is written
            # tells which one ("fleuve" is written far more than "flue"), as a share of an average word of the texts
            $counted = Get-LambekWordCount -Language $Language
            if ($counted) {
                for ($w = 0; $w -lt $words.Count; $w++) {
                    for ($o = 0; $o -lt $words[$w].Count; $o++) {
                        if ($model.Knows($words[$w][$o])) { continue }
                        $share = [math]::Log10(($counted.Counts.Of($words[$w][$o]) + 0.5) / $counted.Average)
                        $priors[$w][$o] += [math]::Max(-4.0, [math]::Min(3.0, $share))
                    }
                }
            }
            # (a path, a file name or an extension is no sentence the model heard: each is read as a name, of the same
            # length so the words keep their place)
            $heard = [regex]::Replace($repaired, '(?<!\S)\S*(?:[\\/:]|\.\p{L})\S*', { param($m) 'X' + [string]::new('x', $m.Value.Length - 1) })
            $read = $model.Decode($heard, [int[]] @($doubtful | ForEach-Object Start), [string[][]] $words, [double[][]] $priors, $dictionary)
            for ($w = $doubtful.Count - 1; $w -ge 0; $w--) {
                if ($read[$w][0] -eq 0 -or $read[$w][1] -lt $script:SlipMargin) { continue }
                $with = $words[$w][[int] $read[$w][0]]
                $at = $doubtful[$w]
                $repaired = $repaired.Substring(0, $at.Start) + $with + $repaired.Substring($at.Start + $at.Word.Length)
                $changes.Insert(0, [pscustomobject]@{ From = $at.Word; To = $with; Sense = 'spelling' })
            }
        }
    }

    # A word that stands where a pack reads a name, once the words around it are right, is that name as it was typed:
    # "stopp the servce spooler" stops the service spooler, never a service "spoiler"
    foreach ($rule in @($script:Packs.Values | ForEach-Object { $_.Entities } | Where-Object { $_.Kind -eq 'text' })) {
        foreach ($span in @([regex]::Matches($repaired, $rule.Pattern) | Sort-Object Index -Descending)) {
            $value = $span.Groups['v']
            if (-not $value.Success) { continue }
            $change = @($changes | Where-Object { $_.Sense -eq 'spelling' -and $_.To -ceq $value.Value }) | Select-Object -First 1
            if (-not $change) { continue }
            $repaired = $repaired.Substring(0, $value.Index) + $change.From + $repaired.Substring($value.Index + $value.Length)
            [void] $changes.Remove($change)
        }
    }
    if ($changes.Count -eq 0) { return $none }
    return [pscustomobject]@{ Text = $repaired; Changes = $changes.ToArray() }
}
