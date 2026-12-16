function Get-LambekProposerSeed {
    # The sentences of the packs in every language: the examples of each action, its title, and each verb only it has
    $owners = @{}
    foreach ($pack in $script:Packs.Values) {
        foreach ($action in $pack.Actions) {
            foreach ($verb in @($action.Verbs)) {
                if (-not $owners.ContainsKey($verb)) { $owners[$verb] = @() }
                $owners[$verb] = @($owners[$verb]) + @($action.Id)
            }
        }
    }
    foreach ($pack in $script:Packs.Values) {
        foreach ($action in $pack.Actions) {
            foreach ($language in @($action.Examples.Keys | Sort-Object)) {
                $lexicon = $null
                if ($language -in (Get-LambekAvailableLanguage)) { $lexicon = Get-LambekLexicon -Language $language }
                foreach ($example in @($action.Examples[$language])) {
                    $words = [LambekTransformerText]::Words($example)
                    # The words of the sentence that say the action (a verb of the action, or a form of one)
                    $verbs = @(foreach ($word in $words) {
                            $base = $word
                            if ($lexicon -and $lexicon.BaseForms.ContainsKey($word)) { $base = $lexicon.BaseForms[$word] }
                            if ($word -in $action.Verbs -or $base -in $action.Verbs) { $word }
                        })
                    [pscustomobject]@{ Words = $words; Label = $action.Id; Language = $language; Verbs = $verbs }
                }
                if ($action.Title -is [System.Collections.IDictionary] -and $action.Title.Contains($language)) {
                    [pscustomobject]@{ Words = [LambekTransformerText]::Words($action.Title[$language]); Label = $action.Id; Language = $language; Verbs = @() }
                }
                if ($pack.Words.ContainsKey($language)) {
                    foreach ($verb in @($action.Verbs)) {
                        if ($pack.Words[$language].ContainsKey($verb) -and @($owners[$verb]).Count -eq 1) {
                            [pscustomobject]@{ Words = [string[]] @($verb); Label = $action.Id; Language = $language; Verbs = @() }
                        }
                    }
                }
            }
        }
    }
}
