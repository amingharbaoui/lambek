function Get-LambekVerbForce {
    # What a verb does to the act said after it, by the meanings of the dictionary: 'Prevents' when one of its meanings
    # is preventing or a way of it ("empeche la suppression", "avoid the deletion"), else 'Causes' when one is causing or
    # performing or a way of it ("force the deletion", "effectue la copie"). Nothing for any other word ("annule la
    # copie"), nor for a verb the dictionary has no meaning for
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Language,

        [Parameter(Mandatory)]
        [string] $Word
    )

    $dictionary = Get-LambekDictionary -Language $Language
    $english = Get-LambekDictionary -Language 'en'
    if (-not $dictionary -or -not $english) { return }
    $makes = @($english.Senses('cause', 'en', 'v')) + @($english.Senses('execute', 'en', 'v') | Where-Object { 'perform' -in $english.Members($_, 'en') })
    $stops = @($english.Senses('prevent', 'en', 'v'))

    $known = @($dictionary.Lemmas((ConvertTo-LambekNormalizedText -Text $Word), $Language))
    $lemmas = @($known | Where-Object { $_.Pos -eq 'v' } | ForEach-Object { $_.Lemma })
    # (a form the dictionary does not have, "forceer": the verb the forms learned make of it, "forceren")
    if ($known.Count -eq 0) {
        $model = Get-LambekFormModel -Language $Language
        if ($model) { $lemmas = @($model.Tagger.Classes | Where-Object { $_ -like 'VERB|*' } | ForEach-Object { $model.LemmaFor($Word.ToLowerInvariant(), $_) }) }
    }
    $causes = $false
    foreach ($lemma in @($lemmas | Select-Object -Unique)) {
        $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $next = [System.Collections.Generic.Queue[string]]::new([string[]] @($dictionary.Senses($lemma, $Language, 'v')))
        while ($next.Count -gt 0) {
            $meaning = $next.Dequeue()
            if (-not $seen.Add($meaning)) { continue }
            if ($meaning -in $stops) { return 'Prevents' }
            if ($meaning -in $makes) { $causes = $true }
            foreach ($link in $dictionary.Links($meaning)) { if ($link.StartsWith('hyper:')) { $next.Enqueue($link.Substring(6)) } }
        }
    }
    if ($causes) { return 'Causes' }
}
