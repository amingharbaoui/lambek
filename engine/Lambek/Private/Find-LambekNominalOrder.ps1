function Find-LambekNominalOrder {
    # A request said with the noun of its action instead of its verb ("Force the deletion of read-only files", "la
    # eliminacion de archivos"): the same request said from that noun on, with the verb ("delete read-only files"), when
    # it names a thing the verb acts on and Lambek reads an action in it. The verb itself said as a noun, after a small
    # word, is one too ("das Loeschen von Dateien", "het verwijderen van bestanden"). Only a proposal: the user says it, or
    # yes, for it to be read.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $small = Get-LambekLearnedSmallWord -Language $Language
    # (a small word that lost its last letter is written against the noun: "l'eliminazione", "l'effacement")
    $words = @(foreach ($word in (ConvertTo-LambekBareRequest -Text $Text).Trim() -split '\s+') {
            if ($word -match "^(\p{L}{1,4})['\u2019](\p{L}{3,}\P{L}*)$" -and $small.Contains((ConvertTo-LambekNormalizedText -Text $Matches[1]) + "'")) { "$($Matches[1])'"; $Matches[2] }
            elseif ($word) { $word }
        })
    if ($words.Count -lt 2) { return }
    $plains = @($words | ForEach-Object { if ($_.EndsWith("'")) { $_ } else { ConvertTo-LambekNormalizedText -Text ($_ -replace '^\p{P}+|\p{P}+$', '') } })
    $lexicon = Get-LambekLexicon -Language $Language
    $grammar = Get-LambekGrammarLexicon -Language $Language
    # The things a verb of an order acts on ("s o^l": a thing of type o), none when it is no such verb
    $thingsOf = {
        param([string] $Word)
        if (-not $Word -or -not $grammar.Words.ContainsKey($Word)) { return @() }
        return @(@($grammar.Words[$Word]) | Where-Object { "$_" -match '^s (\w)\^l$' } | ForEach-Object { "$_".Substring(2, 1) })
    }
    # The verb each word says as a noun: the one it is made from, or itself after a small word
    $acts = @(for ($i = 0; $i -lt $words.Count - 1; $i++) {
            $made = $(if ($plains[$i]) { Get-LambekDeverbal -Language $Language -Word $plains[$i] })
            if (-not $made -and $i -gt 0 -and $small.Contains($plains[$i - 1]) -and @(& $thingsOf $plains[$i]).Count -gt 0) { $made = $words[$i].ToLowerInvariant() }
            "$made"
        })
    # (most requests have none: nothing else is read for them)
    if (-not ($acts | Where-Object { $_ })) { return }
    $model = Get-LambekFormModel -Language $Language

    for ($i = 0; $i -lt $words.Count - 1; $i++) {
        $verb = $acts[$i]
        if (-not $verb) { continue }

        # What the request says of the act must make it happen ("force the deletion"), or say nothing ("the deletion"):
        # never its contrary proposed for "do not force the deletion", "prevent the deletion", "without the deletion"
        $before = @($plains | Select-Object -First $i | Where-Object { $_ })
        if (@($before | Where-Object { $_ -in $lexicon.Negations -or $_ -in $lexicon.Exclusions }).Count -gt 0) { return }
        if (@($before | Where-Object { -not $small.Contains($_) -and -not $lexicon.StopWords.Contains($_) -and (Get-LambekVerbForce -Language $Language -Word $_) -ne 'Causes' }).Count -gt 0) { continue }

        # (the rest names a thing the verb acts on: "la creation du monde" is no request to create a file. Both are read
        # as the packs know them: "effacer" is "supprimer", "arquivos" is "ficheiro")
        $rest = @($words | Select-Object -Skip ($i + 1))
        $read = @((ConvertTo-LambekRequest -Text ((@($verb) + $rest) -join ' ') -Language $Language).Words)
        $things = @(& $thingsOf "$($read[0])")
        if ($things.Count -eq 0) { continue }
        # (not a small word: "todo", "tout" are no thing the request names)
        $named = @($read | Select-Object -Skip 1 | Where-Object { -not $small.Contains($_) -and $grammar.Words.ContainsKey($_) -and @(@($grammar.Words[$_]) | Where-Object { "$_" -in $things }).Count -gt 0 })
        if ($named.Count -eq 0) { continue }
        $tied = $small.Contains((ConvertTo-LambekNormalizedText -Text $rest[0]))
        $halves = $null
        $cut = $model -and $model.Contractions.TryGetValue($rest[0].ToLowerInvariant(), [ref] $halves)
        # (nor what is said of the act itself: "l'arret force du service". The first word of all may be the verb, that
        # the language writes as its noun: "lista solo archivos")
        if (-not $tied -and -not $cut -and "$($read[1])" -notin $named -and ($i -gt 0 -or (Get-LambekVerbForce -Language $Language -Word $rest[0]))) { continue }

        # The rest of the request after the noun, without the small word that tied it to the noun ("of"), or with it. Of a
        # small word the treebanks cut in two ("des": "de les", "dei": "di i") only the first half ties: the other stays.
        # A language that puts the thing before the verb too says it so: "Dateien loeschen", "bestanden verwijderen"
        $tails = [Collections.Generic.List[string]]::new()
        if ($cut) {
            $halves = @("$halves".Split(' ', [StringSplitOptions]::RemoveEmptyEntries))
            if ($halves.Count -eq 2 -and $small.Contains((ConvertTo-LambekNormalizedText -Text $halves[0]))) { $tails.Add((@($halves[1]) + @($rest | Select-Object -Skip 1)) -join ' ') }
        }
        if ($tied) { $tails.Add(@($rest | Select-Object -Skip 1) -join ' ') }
        $tails.Add($rest -join ' ')
        $last = @(@($grammar.Words["$($read[0])"]) | Where-Object { "$_" -match '^\w\^r s$' }).Count -gt 0
        $tries = @(foreach ($tail in $tails) {
                $tail = $tail.TrimEnd('.', '!', '?', ':', ';')
                if ($last) { "$tail $verb" }
                "$verb $tail"
            })
        foreach ($try in $tries) {
            $plan = New-LambekPlan -Text $try -NoRecall
            if (@($plan.Steps | Where-Object { $_.Action }).Count -gt 0) { return $try }
        }
    }
}
