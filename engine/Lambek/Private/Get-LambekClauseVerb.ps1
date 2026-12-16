function Get-LambekClauseVerb {
    # The words that open an action in the packs, and their forms
    $verbs = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($pack in $script:Packs.Values) {
        foreach ($language in $pack.Words.Keys) {
            # (a word of place that opens or ends a sentence, "in C:\A, ...", is no action: "...and in Paris")
            $actionWords = @($pack.Words[$language].Keys | Where-Object { @(@($pack.Words[$language][$_]) | Where-Object { $_ -match '(^|\s)s(\s|$)' -and $_ -notmatch 's\^r s|^s s\^l d\^l$' }).Count -gt 0 })
            foreach ($word in $actionWords) { [void] $verbs.Add($word) }
            if ($pack.BaseForms.ContainsKey($language)) {
                foreach ($form in $pack.BaseForms[$language].Keys) {
                    if ($pack.BaseForms[$language][$form] -in $actionWords) { [void] $verbs.Add($form) }
                }
            }
        }
    }
    return , $verbs
}
