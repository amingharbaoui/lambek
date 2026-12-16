function Test-LambekFactAround {
    # Only a question word and small words around what is asked ("quelle est", "what is the"), and a question indeed:
    # a question word, or the question mark
    param([string[]] $Words, [hashtable] $Facts, [bool] $Asked)

    $fillers = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Facts['Fillers']), [StringComparer]::Ordinal)
    # (only the question words that ask for the thing itself: "quel age a [le president de la France]" asks about it)
    $phrases = @($Facts['Questions'].Keys | Where-Object { $_ -in 'who', 'what', 'yesno' } | ForEach-Object { @($Facts['Questions'][$_]) })
    $read = [bool[]]::new($Words.Count)
    $question = $false
    foreach ($span in @(Find-LambekFactSpan -Words $Words -Phrases $phrases)) {
        $question = $true
        for ($k = $span.Start; $k -lt $span.Start + $span.Length; $k++) { $read[$k] = $true }
    }
    for ($k = 0; $k -lt $Words.Count; $k++) { if (-not $read[$k] -and -not $fillers.Contains($Words[$k])) { return $false } }
    return ($question -or $Asked)
}
