function Repair-LambekCapital {
    # A word with a capital that no dictionary knows ("Frahce", "Bressil", "Clmbien"), read again:
    #   a name Lambek knows (Data/Knowledge), alone or in a longer name of the sentence, is never changed ("Pau" is
    #   not "Paul", "Madame Bovary" stays);
    #   the first word of a sentence may be a small word of the language: one slip from exactly one of its question
    #   words, the words its questions start with, or its small words ("Clmbien": Combien), it is that word;
    #   one slip from exactly one name the user said before (told in this conversation, or kept in the journal), it
    #   is that name ("Mzrie" after "Marie habite a Lyon"): a name said is never changed;
    #   in a question about the world (as the router of acts reads it), one slip from exactly one name of one word
    #   Lambek knows, or from one far better known than any other (ten times the pages telling of it), it is that name,
    #   as it is written in the language ("Frahce": France). Elsewhere a name may be new ("Tweety est un oiseau" is not
    #   "Twenty"): it stays as it was typed. The known names come from Wikidata, never from what users typed
    param([string] $Word, [int] $Index, [string] $Text, [string] $Language, [object] $Lexicon,
        [System.Collections.Generic.List[object]] $Changes, [ref] $Shift)

    $facts = Get-LambekFactBase
    $plain = $(if ($facts) { [LambekFacts]::Plain($Word) } else { '' })
    if ($facts -and @($facts.Find($plain) | Where-Object { $_.Start -eq 0 -and $_.Length -eq 1 }).Count -gt 0) { return $Word }
    # (nor a word of a longer name the sentence holds: "Bovary" in "Madame Bovary" is no slip of "Brovary")
    if ($facts -and @($facts.Find([LambekFacts]::Plain($Text)) | Where-Object { $_.Length -gt 1 -and ($_.Name -split ' ') -contains $plain }).Count -gt 0) { return $Word }

    $with = $null
    $first = $Index -eq 0 -or $Text.Substring(0, $Index) -match '(^|[.!?]\s+)[^\p{L}\p{N}]*$'
    # (a word joined to another written with a capital by a word that joins, as its treebanks tag it, is one of names
    # said together, never a small word: "Pumi e Momo" is no "Puoi e Momo")
    $forms = Get-LambekFormModel -Language $Language
    $joined = $false
    $after = [regex]::Match($Text.Substring($Index + $Word.Length), '^\s+(\p{Ll}+)\s+\p{Lu}\p{Ll}')
    if ($forms -and $after.Success) {
        $tags = $null
        $joined = $forms.Tags.TryGetValue($after.Groups[1].Value, [ref] $tags) -and @($tags).Count -gt 0 -and "$(@($tags)[0])" -like 'CCONJ|*'
    }
    if ($first -and -not $joined) {
        $lower = $Word.ToLowerInvariant()
        $starts = @(if ($Lexicon.Dialogue -and $Lexicon.Dialogue['QuestionStarts']) { $Lexicon.Dialogue['QuestionStarts'] })
        $small = @(@($Lexicon.Interrogatives) + @($Lexicon.StopWords) + $starts | Where-Object { $_ -match '^\p{L}+$' -and [LambekDictionary]::Slip($_, $lower) } | Select-Object -Unique)
        # (but no verb its treebanks only write conjugated before another conjugated verb: the word is then what the
        # verb after it is said of, "Pumi e un coniglio" is no "Puoi e un coniglio")
        $next = [regex]::Match($Text.Substring($Index + $Word.Length), '^\s+(\p{L}+)')
        if ($small.Count -eq 1 -and $forms -and $next.Success) {
            # (as its treebanks tag it; a word they never met, as the dictionary the language learned its words from
            # gives it: a verb said of a person)
            $finite = {
                param([string] $one)
                $tags = $null
                if ($forms.Tags.TryGetValue($one.ToLowerInvariant(), [ref] $tags) -and @($tags).Count -gt 0) {
                    return @(@($tags) | Where-Object { "$_" -notmatch '^(AUX|VERB)\|' -or "|$_|" -notmatch '\|VerbForm=Fin\|' }).Count -eq 0
                }
                $entries = $null
                if ($forms.Lexicon -and $forms.Lexicon.TryGet($one, [ref] $entries) -and @($entries).Count -gt 0) {
                    return @(@($entries) | Where-Object { "$($_.Upos)" -notin 'AUX', 'VERB' -or "|$($_.Feats)|" -notmatch '\|Person=' }).Count -eq 0
                }
                return $false
            }
            if ((& $finite $small[0]) -and (& $finite $next.Groups[1].Value)) { $small = @() }
        }
        if ($small.Count -eq 1) { $with = $small[0].Substring(0, 1).ToUpperInvariant() + $small[0].Substring(1) }
    }
    if (-not $with) {
        # (the names the user said before, told in this conversation or kept in the journal: for this user only,
        # never knowledge) a name said is never changed; one slip from exactly one of them, it is that one
        $said = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($entry in (Get-LambekBoard).Entries()) {
            if ($entry.Source -notin 'user', 'journal' -or -not $entry.Payload -or -not $entry.Payload.PSObject.Properties['Text']) { continue }
            foreach ($name in [regex]::Matches([string] $entry.Payload.Text, '(?<![\p{L}\p{N}])\p{Lu}\p{Ll}+(?![\p{L}\p{N}])')) { [void] $said.Add($name.Value) }
        }
        if ($said.Contains($Word)) { return $Word }
        $close = @($said | Where-Object { [LambekDictionary]::Slip($_, $Word) })
        if ($close.Count -eq 1) { $with = $close[0] }
    }
    if (-not $with -and $facts) {
        $route = Get-LambekRoute -Text $Text -Language $Language
        if (-not $route -or $route.Act -ne 'World') { $facts = $null }
        # (only in a question: what is told may name what Lambek does not know, "Fips e Momo sono conigli" is no
        # "Fils", a river; a question is asked by its mark, or by a word the language asks with first)
        $sentence = @([regex]::Split($Text, '(?<=[.!?])\s+') | Where-Object { $_ -match [regex]::Escape($Word) })
        $asked = $sentence.Count -gt 0 -and $sentence[0].TrimEnd() -match '[?\u00BF\u061F\uFF1F]$'
        if (-not $asked -and $sentence.Count -gt 0) {
            $opening = ConvertTo-LambekNormalizedText -Text (@($sentence[0].Trim() -split '\s+')[0] -replace '^\p{P}+', '')
            $starts = @(@($Lexicon.Interrogatives) + @(if ($Lexicon.Dialogue -and $Lexicon.Dialogue['QuestionStarts']) { $Lexicon.Dialogue['QuestionStarts'] }) | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
            $asked = $opening -in $starts
        }
        if (-not $asked) { $facts = $null }
    }
    if (-not $with -and $facts) {
        $near = @($facts.Near($plain))
        $best = $(if ($near.Count -eq 1) { $near[0] } elseif ($near.Count -gt 1 -and $near[0].Things[0].Links -ge 10 * [math]::Max(1, $near[1].Things[0].Links)) { $near[0] })
        if ($best) {
            $label = $best.Things[0].Label($Language)
            $with = $(if ($label -and [LambekFacts]::Plain($label) -eq $best.Name) { $label } else { $best.Name.Substring(0, 1).ToUpperInvariant() + $best.Name.Substring(1) })
        }
    }
    if (-not $with) { return $Word }
    $Changes.Add([pscustomobject]@{ From = $Word; To = $with; Sense = 'spelling' })
    $Shift.Value += $with.Length - $Word.Length
    return $with
}
