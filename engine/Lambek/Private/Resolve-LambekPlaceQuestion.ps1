function Resolve-LambekPlaceQuestion {
    # "what is in my Downloads folder?", "qu'est-ce qu'il y a dans C:\Temp ?": what a place holds is its files, so the
    # question is read as the one that names them ("which files are in..."). Taken only when it asks what, with small
    # words alone up to the place, and when that other question is ready and only reads
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    if ($Text.Length -gt 200) { return $null }
    $request = ConvertTo-LambekRequest -Text $Text
    $paths = @($request.Entities)
    if ($paths.Count -ne 1 -or "$($paths[0].Type)" -ne 'path') { return $null }
    $tokens = @($request.Tokens)
    if ($tokens.Count -lt 3 -or $tokens[-1] -ne '_path_') { return $null }
    $language = $request.Language
    $lexicon = Get-LambekLexicon -Language $language
    $model = Get-LambekFormModel -Language $language
    if (-not $model) { return $null }

    # The place word right before the place (past an article): the question is about what is there
    $places = @(Get-LambekPlaceWord -Language $language)
    $last = @($tokens[-3..-2] | Where-Object { $_ -in $places }) | Select-Object -Last 1
    if (-not $last) { return $null }

    $plainText = ConvertTo-LambekNormalizedText -Text $Text
    $from = [regex]::Matches($plainText, "(?<![\p{L}-])$([regex]::Escape($last))(?!\p{L})")
    if ($from.Count -eq 0 -or $plainText.Length -ne $Text.Length) { return $null }
    $at = $from[$from.Count - 1].Index
    $rest = $Text.Substring($at).TrimEnd('?', ' ', [char] 0xA0, [char] 0x202F)

    # What comes before it: small words only, one of them asking what (never who, when, where, how or why: the question
    # words of the facts of the world say which ones ask another thing)
    $facts = $lexicon.Facts
    $questions = if ($facts -and $facts['Questions']) { $facts['Questions'] } else { @{} }
    $other = @('who', 'when', 'where' | ForEach-Object { @($questions[$_]) } | Where-Object { $_ -and $_ -notin @($questions['what']) })
    # ("qu'y a-t-il": however the tagger reads them, the words alone that ask what)
    $asking = @(@($questions['what']) + @($lexicon.Interrogatives) | Where-Object { $_ -and "$_" -notmatch ' ' })
    $problems = if ($lexicon.Dialogue) { $lexicon.Dialogue['Problems'] }
    $have = if ($problems) { "$($problems['Have'])" }
    $small = Get-LambekLearnedSmallWord -Language $language
    # (joined to its verb by a hyphen, a pronoun is read apart: "y a-t-il")
    $before = $Text.Substring(0, $at) -replace '(?<=\p{L})-(?:\p{L}-)?(?=\p{L}+(?:\W|$))', ' '
    $asks = $false
    foreach ($token in $model.ReadText($before)) {
        $plain = (ConvertTo-LambekNormalizedText -Text "$($token.Form)").Trim("'", [char] 0x2019)
        if (-not $plain -or "$($token.Upos)" -in 'PUNCT', 'SYM') { continue }
        if ($plain -in @($lexicon.Negations) -or $plain -in @($lexicon.Exclusions) -or $plain -in $other) { return $null }
        # (what was there before, or what "you" do there, is another question)
        if ("|$($token.Feats)|" -match '\|(?:Person=2|Tense=(?:Past|Imp))\|') { return $null }
        if ("|$($token.Feats)|" -match '\|PronType=(?:\w+,)*Int' -and "$($token.Upos)" -ne 'ADV') { $asks = $true; continue }
        if ($plain -in $asking) { $asks = $true; continue }
        if ($have -and (ConvertTo-LambekNormalizedText -Text "$($token.Lemma)") -eq $have) { continue }
        # ("what can I do there": what is asked is an act)
        if ("|$($token.Feats)|" -match '\|VerbForm=Inf\|') { return $null }
        if ($lexicon.StopWords.Contains($plain) -or $small.Contains($plain) -or "$($token.Upos)" -in 'DET', 'PRON', 'AUX', 'ADP', 'PART', 'SCONJ') { continue }
        return $null
    }
    if (-not $asks) { return $null }

    $types = (Get-LambekGrammarLexicon -Language $language).Words
    $files = @($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { $_['Which'] } | ForEach-Object { $_['Which']['Nouns'] } | Select-Object -Unique | Where-Object { $types.ContainsKey("$_") })
    # ("which files...", or with the verb that shows them, in a language whose question words take no noun)
    $shows = @($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { $_.Risk -eq 'low' -and -not $_['Writes'] -and @($_.Parameters | Where-Object { $_.Name -eq 'Path' }).Count -gt 0 } | ForEach-Object { $_.Verbs })
    foreach ($which in @(@($lexicon.Interrogatives) + $shows | Where-Object { @($types["$_"]) -contains 's o^l' } | Select-Object -Unique)) {
        foreach ($noun in $files) {
            $plan = New-LambekPlan -Text "$which $noun $rest" -NoRecall -Bare
            $steps = @($plan.Steps)
            if ($plan.Status -ne 'Ready' -or $steps.Count -ne 1 -or -not $steps[0].Action) { continue }
            $action = (Get-LambekAction -Id $steps[0].Action).Action
            if ($action.Risk -ne 'low' -or @($action['Writes'] | Where-Object { $_ }).Count -gt 0) { continue }
            if (@($steps[0].Parameters.Keys).Count -ne 1 -or -not $steps[0].Parameters.Contains('Path')) { continue }
            $plan.Original = $Text
            return $plan
        }
    }
}
