function Get-LambekIntentEvidence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Request
    )

    $language = $Request.Language
    # The reading already checked when the request was repaired
    $grammar = $null
    if ($Request.PSObject.Properties['Grammar']) { $grammar = $Request.Grammar }
    if (-not $grammar) { $grammar = Resolve-LambekGrammar -Request $Request }
    $index = Get-LambekActionIndex -Language $language

    # Similarity to every example, grouped by action, on the predicate only (one call to Native/Lambek.cs per example)
    # A word of another language is compared in the language of the sentence, through the glosses of the packs
    $said = @($Request.Terms)
    if ($Request.PSObject.Properties['Borrowed'] -and $Request.Borrowed -and $Request.Borrowed.Count -gt 0) {
        $said = @($said | ForEach-Object { if ($Request.Borrowed.Contains($_)) { ConvertTo-LambekMatrixWord -Word $_ -From $Request.Borrowed[$_] -To $language } else { $_ } })
    }
    $terms = Get-LambekCoreTerm -Terms $said -Known $index.Known
    $nGrams = [string[]] @(Get-LambekCharNGram -Terms $terms)
    $byAction = [ordered]@{}
    foreach ($entry in $index.Entries) {
        $scores = [LambekMeasure]::Similarity($terms, $nGrams, [string[]] @($entry.Terms), [string[]] @($entry.NGrams), $index.Model.Idf, $index.Model.UnknownIdf)
        $similarity = [pscustomobject]@{ EditSimilarity = $scores[0]; WordJaccard = $scores[1]; NGramJaccard = $scores[2]; Cosine = $scores[3] }

        $id = $entry.Action.Id
        if (-not $byAction.Contains($id)) {
            $byAction[$id] = [pscustomobject]@{
                Action       = $entry.Action
                Pack         = $entry.Pack
                GrammarScore = 0.0
                Examples     = [System.Collections.Generic.List[object]]::new()
            }
        }
        $byAction[$id].Examples.Add($similarity)
    }

    # Grammar score: the verb of the action is typed by its own pack; in a sentence, only the head verb counts in full
    $head = $null
    if ($grammar.PSObject.Properties['Head']) { $head = $grammar.Head }
    # A verb said with a negation right before or after it is what must not be done ("ne supprime pas les fichiers,
    # affiche-les", "don't delete the files, list them"): when another verb of an action is said without one, that verb
    # is the one asked about (the negation is still asked, New-LambekIntentCard: nothing is done)
    # And with no head, a verb said as a gerund after a verb of an action said otherwise stands in its clause: it is
    # that verb ("Mueve archivos..., mostrando archivos..."; "Simulate starting a service, displaying..." keeps its first)
    # So does an infinitive a small word ties to what is said before it, once the first verb has its thing ("Detiene un
    # servicio usando el nombre para mostrar"; "comienza a borrar los archivos" is borrar: nothing stands between)
    $weak = @{}
    $actionVerbs = @($grammar.Assignment | Where-Object { $item = $_; @($byAction.Values | Where-Object { $item.Word -in $_.Action.Verbs }).Count -gt 0 })
    if (@($actionVerbs | ForEach-Object Word | Select-Object -Unique).Count -gt 1) {
        $lexicon = Get-LambekLexicon -Language $language
        $words = @($Request.Words)
        $negated = @{}
        foreach ($item in $actionVerbs) {
            $at = [int] $item.Position
            $near = @($(if ($at -gt 0) { $words[$at - 1] }), $(if ($at + 1 -lt $words.Count) { $words[$at + 1] }))
            if (@($near | Where-Object { $_ -and $_ -in $lexicon.Negations }).Count -gt 0) { $negated[$at] = $true }
        }
        if ($negated.Count -gt 0 -and @($actionVerbs | Where-Object { -not $negated.ContainsKey([int] $_.Position) }).Count -gt 0) {
            foreach ($at in $negated.Keys) { $weak[$at] = 0.0 }
        }
        $tokens = @($Request.Tokens)
        $model = $null
        if (-not $head -and $tokens.Count -eq $words.Count) { $model = Get-LambekFormModel -Language $language }
        if ($model) {
            $read = @($model.Read([string[]] $tokens))
            if ($read.Count -eq $tokens.Count) {
                $clause = @{}
                foreach ($item in $actionVerbs) {
                    $at = [int] $item.Position
                    if ("|$($read[$at].Feats)|" -match '\|VerbForm=(Ger|Conv)\|' -and -not $read[$at].Doubt) { $clause[$at] = $true; continue }
                    if ($at -lt 2 -or "|$($read[$at].Feats)|" -notlike '*|VerbForm=Inf|*' -or $read[$at - 1].Upos -notin 'ADP', 'PART', 'SCONJ') { continue }
                    $first = [int] ($actionVerbs | ForEach-Object { [int] $_.Position } | Measure-Object -Minimum).Minimum
                    if (@($grammar.Assignment | Where-Object { [int] $_.Position -gt $first -and [int] $_.Position -lt $at -and "$($_.Type)" -match '^[a-z]$' }).Count -gt 0) { $clause[$at] = $true }
                }
                foreach ($at in @($clause.Keys)) {
                    $before = @($actionVerbs | Where-Object { [int] $_.Position -lt $at -and -not $clause.ContainsKey([int] $_.Position) -and -not $weak.ContainsKey([int] $_.Position) })
                    if ($before.Count -gt 0 -and -not $weak.ContainsKey($at)) { $weak[$at] = 0.5 }
                }
            }
        }
    }
    foreach ($candidate in $byAction.Values) {
        foreach ($item in $grammar.Assignment) {
            if ($item.Word -notin $candidate.Action.Verbs) { continue }
            if ($weak.ContainsKey([int] $item.Position)) {
                if ($candidate.GrammarScore -lt $weak[[int] $item.Position]) { $candidate.GrammarScore = $weak[[int] $item.Position] }
                continue
            }
            if ($head -and $item.Position -ne $head.Position) {
                if ($candidate.GrammarScore -lt 0.5) { $candidate.GrammarScore = 0.5 }
                continue
            }

            $packTypes = @()
            # A verb of another language in the sentence is typed in its own language
            $keys = @('*', $language)
            if ($Request.PSObject.Properties['Borrowed'] -and $Request.Borrowed -and $Request.Borrowed.Contains($item.Word)) { $keys += $Request.Borrowed[$item.Word] }
            foreach ($key in $keys) {
                $words = $candidate.Pack.Words
                if ($words.ContainsKey($key) -and $words[$key].ContainsKey($item.Word)) {
                    $packTypes += $words[$key][$item.Word]
                }
            }

            # When the sentence is incomplete, every pack that knows the verb gets the same score, unless the verb did
            # take its thing: "Muestra los procesos en ejecucion" does not reduce, but "mostrar" (s x^l) took
            # "proceso" (x), so only a pack that types the verb so reads it
            $took = $false
            if (-not $grammar.IsSentence -and "$($item.Type)" -match '\^') {
                $wants = @([regex]::Matches("$($item.Type)", '([a-z]+)\^[lr]') | ForEach-Object { $_.Groups[1].Value })
                $took = $wants.Count -gt 0 -and @($wants | Where-Object { $_ -in @($grammar.Missing) }).Count -eq 0
            }
            if ($item.Type -in $packTypes -or (-not $grammar.IsSentence -and -not $took -and $packTypes.Count -gt 0)) {
                $candidate.GrammarScore = 1.0
            }
            elseif ($candidate.GrammarScore -lt 0.5) {
                $candidate.GrammarScore = 0.5
            }
        }
    }

    # The second structural satellite: DisCoCat says which actions the reduction itself allows.
    # Without a whole sentence it says nothing (one half for each)
    # The function gives its list as one object: it is opened here, so each action can be looked up in it
    $meaning = [string[]] @(Get-LambekMeaning -Grammar $grammar -Language $language | ForEach-Object { $_ })
    foreach ($candidate in $byAction.Values) {
        $structure = 0.5
        if ($grammar.IsSentence) { $structure = [double] ($candidate.Action.Id -in $meaning) }
        $candidate | Add-Member -NotePropertyName StructureScore -NotePropertyValue $structure -Force
    }

    return [pscustomobject]@{
        Request    = $Request
        Grammar    = $grammar
        Meaning    = $meaning
        Candidates = @($byAction.Values)
        Guess      = Get-LambekTypeGuess -Request $Request -Grammar $grammar
    }
}
