function Find-LambekNominalOrder {
    # A request said with the noun of its action instead of its verb ("Force the deletion of read-only files", "la
    # eliminacion de archivos"): the same request said from that noun on, with the verb ("delete read-only files"), when
    # it names a thing the verb acts on and Lambek reads an action in it. Only a proposal: the user says it, or yes, for
    # it to be read.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $words = @($Text.Trim() -split '\s+' | Where-Object { $_ })
    if ($words.Count -lt 2) { return }
    # (most requests have no noun of an act: nothing else is read for them)
    $nouns = @($words | ForEach-Object { ConvertTo-LambekNormalizedText -Text ($_ -replace '^\p{P}+|\p{P}+$', '') } | Where-Object { $_ -and (Get-LambekDeverbal -Language $Language -Word $_) })
    if ($nouns.Count -eq 0) { return }
    $grammar = Get-LambekGrammarLexicon -Language $Language
    $small = Get-LambekLearnedSmallWord -Language $Language
    # The things a verb of an order acts on ("s o^l": a thing of type o), none when it is no such verb
    $thingsOf = {
        param([string] $Word)
        if (-not $grammar.Words.ContainsKey($Word)) { return @() }
        return @(@($grammar.Words[$Word]) | Where-Object { "$_" -match '^s (\w)\^l$' } | ForEach-Object { "$_".Substring(2, 1) })
    }
    # (the words of the rest, as the packs know them: "fichiers" is "fichier")
    $known = $grammar.Words

    for ($i = 0; $i -lt $words.Count - 1; $i++) {
        $plain = ConvertTo-LambekNormalizedText -Text ($words[$i] -replace '^\p{P}+|\p{P}+$', '')
        if (-not $plain) { continue }
        $verb = $null
        $things = @()
        $made = Get-LambekDeverbal -Language $Language -Word $plain
        if ($made) { $things = @(& $thingsOf (ConvertTo-LambekNormalizedText -Text $made)) }
        if ($things.Count -gt 0) { $verb = $made }
        if (-not $verb) { continue }

        # (the rest names a thing the verb acts on: "la creation du monde" is no request to create a file)
        $rest = @($words | Select-Object -Skip ($i + 1))
        $tokens = @($rest | ForEach-Object { ConvertTo-LambekNormalizedText -Text ($_ -replace '^\p{P}+|\p{P}+$', '') } | Where-Object { $_ -match '^\p{L}+$' })
        if ($tokens.Count -eq 0) { continue }
        $bases = @(ConvertTo-LambekBaseForm -Tokens $tokens -Language $Language)
        # (not a small word: "todo", "tout" are no thing the request names)
        $named = @($bases + $tokens | Where-Object { -not $small.Contains($_) -and $known.ContainsKey($_) -and @(@($known[$_]) | Where-Object { "$_" -in $things }).Count -gt 0 })
        if ($named.Count -eq 0) { continue }

        # The rest of the request after the noun, without the small word that tied it to the noun ("of"), or with it
        $tries = [Collections.Generic.List[string]]::new()
        if ($small.Contains((ConvertTo-LambekNormalizedText -Text $rest[0]))) { $tries.Add((@($verb) + @($rest | Select-Object -Skip 1)) -join ' ') }
        $tries.Add((@($verb) + $rest) -join ' ')
        foreach ($try in $tries) {
            $plan = New-LambekPlan -Text $try -NoRecall
            if (@($plan.Steps | Where-Object { $_.Action }).Count -gt 0) { return $try.TrimEnd('.', '!', '?', ':', ';') }
        }
    }
}
