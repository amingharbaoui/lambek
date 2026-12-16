function Get-LambekPartType {
    param([string] $Language)

    # The types the words of the lexicon take, by their part of speech as the learned forms read them out of any
    # sentence ("fichiers": a noun, o; "supprime": a verb, s o^l): the only types a new word of that part may take
    if ($null -eq $script:PartTypes) { $script:PartTypes = @{} }
    $signature = "$Language|" + (@($script:Packs.Values | ForEach-Object { [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($_) }) -join ',')
    if ($script:PartTypes.ContainsKey($signature)) { return $script:PartTypes[$signature] }
    $byPart = @{}
    $model = Get-LambekFormModel -Language $Language
    if ($model) {
        $learned = [LambekLearnedWords]::new($model, $Language)
        $lexicon = Get-LambekGrammarLexicon -Language $Language
        foreach ($word in @($lexicon.Words.Keys | Sort-Object)) {
            # (only the words of one part: "liste" is a noun and a verb, it says nothing of either)
            $parts = @($learned.Lemmas($word, $Language) | ForEach-Object { $_.Pos } | Where-Object { $_ -in 'n', 'v', 'a' } | Select-Object -Unique)
            if ($parts.Count -ne 1) { continue }
            $part = $parts[0]
            if (-not $byPart.ContainsKey($part)) { $byPart[$part] = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal) }
            foreach ($type in $lexicon.Words[$word]) { [void] $byPart[$part].Add($type) }
        }
    }
    $script:PartTypes[$signature] = $byPart
    return $byPart
}
