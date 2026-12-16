function Get-LambekCategorySupport {
    # The verbs a language says "does" with and no more ("does" of "Rex does fly"): the words of its own sentence for
    # what one does ("{0} does {1}") that are none of what it is filled with, read by its forms model. None in most
    # languages ("{0} {1}")
    param([string] $Language)

    if ($null -eq $script:CategorySupport) { $script:CategorySupport = @{} }
    if ($script:CategorySupport.ContainsKey($Language)) { return $script:CategorySupport[$Language] }
    $found = [System.Collections.Generic.List[string]]::new()
    $sentence = "$((Get-LambekCategoryVocabulary -Language $Language).Data['Sentences']['does'])"
    $words = @(($sentence -replace '\{\d+\}', ' ').Trim() -split '\s+' | Where-Object { $_ })
    $model = Get-LambekFormModel -Language $Language
    if ($model -and $words.Count -gt 0) {
        foreach ($reading in $model.Read([string[]] $words)) { if ($reading.Lemma) { $found.Add((ConvertTo-LambekNormalizedText -Text "$($reading.Lemma)")) } }
    }
    $script:CategorySupport[$Language] = $found.ToArray()
    return $script:CategorySupport[$Language]
}
