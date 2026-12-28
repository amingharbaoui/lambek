function Get-LambekActionIndex {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    # Cache
    if ($script:ActionIndexCache.ContainsKey($Language)) {
        return $script:ActionIndexCache[$Language]
    }

    # Example phrases of every action
    $entries = [System.Collections.Generic.List[object]]::new()
    $documents = [System.Collections.Generic.List[object]]::new()

    foreach ($pack in $script:Packs.Values) {
        foreach ($action in $pack.Actions) {
            $examples = @()
            if ($action.Examples.ContainsKey($Language)) {
                $examples = @($action.Examples[$Language])
            }
            # An action the pack has no example of in this language, but words for: its English examples, each word said
            # in the language through the glosses of the pack ("show the services": "mostrar servicio"), a word without
            # one kept as it is (a name, a path)
            $glossed = $null
            if ($examples.Count -eq 0 -and $Language -ne 'en' -and $pack.Gloss -and $pack.Gloss.ContainsKey($Language) -and $action.Examples.ContainsKey('en')) {
                $glossed = @{}
                # (the usual word first, when the pack says which it is: "service" and not "bediening")
                if ($pack.PSObject.Properties['Usual'] -and $pack.Usual -and $pack.Usual.ContainsKey($Language)) { foreach ($word in $pack.Usual[$Language].Keys) { $glossed[$word] = $pack.Usual[$Language][$word] } }
                foreach ($entry in @($pack.Gloss[$Language].GetEnumerator() | Sort-Object Key)) { if (-not $glossed.ContainsKey($entry.Value)) { $glossed[$entry.Value] = $entry.Key } }
            }
            # The verbs of an action are one class: each example also stands with every other verb of the action
            # ("remettre les fichiers vers un dossier" is a move as much as "deplacer les fichiers vers un dossier")
            $verbs = @()
            if ($pack.Words.ContainsKey($Language)) { $verbs = @($action.Verbs | Where-Object { $pack.Words[$Language].ContainsKey($_) }) }

            if ($glossed) {
                foreach ($example in @($action.Examples['en'])) {
                    $request = Read-LambekRequest -Text (Repair-LambekPhrase -Text $example) -Original $example -Language 'en'
                    $terms = [string[]] @($request.Terms | ForEach-Object { if ($glossed.ContainsKey($_)) { $glossed[$_] } else { $_ } })
                    if (@($terms | Where-Object { $glossed.ContainsValue($_) }).Count -eq 0) { continue }
                    # (with every verb of the action, as below, and every word of the language for each thing: the gloss gives
                    # only one, "comenzar" and not "iniciar", "service" and not "dienst")
                    $forms = @(, $terms)
                    for ($t = 0; $t -lt $terms.Count; $t++) {
                        $word = $terms[$t]
                        $others = @($(if ($word -in $verbs) { $verbs } elseif ($pack.Gloss[$Language].ContainsKey($word)) { @($pack.Gloss[$Language].Keys | Where-Object { $pack.Gloss[$Language][$_] -eq $pack.Gloss[$Language][$word] } | Sort-Object) }) | Where-Object { $_ -and $_ -ne $word })
                        foreach ($form in $forms) { foreach ($other in $others) { $copy = [string[]] $form.Clone(); $copy[$t] = $other; $forms += , $copy } }
                    }
                    foreach ($form in $forms) {
                        $entries.Add([pscustomobject]@{ Pack = $pack; Action = $action; Example = $example; Terms = $form; NGrams = @(Get-LambekCharNGram -Terms $form) })
                        $documents.Add($form)
                    }
                }
            }

            foreach ($example in $examples) {
                # Examples are written right: read them as they are, without the repair a request goes through
                $request = Read-LambekRequest -Text (Repair-LambekPhrase -Text $example) -Original $example -Language $Language
                $forms = [System.Collections.Generic.List[object]]::new()
                $forms.Add([pscustomobject]@{ Terms = $request.Terms; NGrams = $request.CharNGrams })
                $said = @($request.Terms | Where-Object { $_ -in $verbs }) | Select-Object -First 1
                if ($said) {
                    foreach ($verb in $verbs) {
                        if ($verb -eq $said) { continue }
                        $terms = [string[]] @($request.Terms | ForEach-Object { if ($_ -eq $said) { $verb } else { $_ } })
                        $forms.Add([pscustomobject]@{ Terms = $terms; NGrams = @(Get-LambekCharNGram -Terms $terms) })
                    }
                }

                foreach ($form in $forms) {
                    $entries.Add([pscustomobject]@{
                            Pack    = $pack
                            Action  = $action
                            Example = $example
                            Terms   = $form.Terms
                            NGrams  = $form.NGrams
                        })
                    $documents.Add($form.Terms)
                }
            }
        }
    }

    # Every term an example holds
    $known = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($terms in $documents) { $known.UnionWith([string[]] @($terms)) }

    # One TF-IDF model for all examples
    $index = [pscustomobject]@{
        Entries   = $entries.ToArray()
        Known     = $known
        Model     = ConvertTo-LambekTfIdfModel -Documents $documents.ToArray()
    }

    $script:ActionIndexCache[$Language] = $index
    return $index
}
