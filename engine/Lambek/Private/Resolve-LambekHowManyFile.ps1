function Resolve-LambekHowManyFile {
    # "combien de fichiers dans C:\Temp ?", "how many .log files are in C:\Temp?": how many there are is said by what lists
    # them ("I found 3 files..."), so the question is read as the one that asks which ("which .log files are in
    # C:\Temp?"). Taken only when it names a place, and when that other question is ready and only reads
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    $request = ConvertTo-LambekRequest -Text $Text
    if (@($request.Entities | Where-Object { "$($_.Type)" -eq 'path' }).Count -ne 1) { return $null }
    $language = $request.Language
    $lexicon = Get-LambekLexicon -Language $language
    $asked = $null
    foreach ($phrase in @($lexicon.HowMany | Where-Object { $_ } | Sort-Object { -"$_".Length })) {
        $match = [regex]::Match($Text, "^\s*$([regex]::Escape("$phrase"))(?!\p{L})\s*", 'IgnoreCase')
        if ($match.Success) { $asked = $match; break }
    }
    if (-not $asked) { return $null }
    $rest = $Text.Substring($asked.Length)
    # (the small word a language puts between how many and the thing: "combien DE fichiers", "combien y a-t-il DE fichiers")
    $links = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($word in @((Get-LambekCategoryVocabulary -Language $language).Data['Of'])) { if ($word) { [void] $links.Add("$word") } }
    $words = [System.Collections.Generic.List[string]]::new()
    foreach ($word in @($rest -split '\s+' | Where-Object { $_ })) { $words.Add($word) }
    for ($i = 0; $i -lt $words.Count - 1; $i++) {
        $plain = ConvertTo-LambekNormalizedText -Text $words[$i]
        if (-not $links.Contains($plain)) { continue }
        # (only before the first thing it counts; what comes before it, "y a-t-il", says only that there are)
        $words.RemoveRange(0, $i + 1)
        break
    }
    if ($words.Count -eq 0) { return $null }
    $rest = $words -join ' '
    foreach ($which in @($lexicon.Interrogatives)) {
        if (@((Get-LambekGrammarLexicon -Language $language).Words["$which"]) -notcontains 's o^l') { continue }
        $plan = New-LambekPlan -Text "$which $rest" -NoRecall -Bare
        $steps = @($plan.Steps)
        if ($plan.Status -ne 'Ready' -or $steps.Count -ne 1 -or -not $steps[0].Action) { continue }
        $action = (Get-LambekAction -Id $steps[0].Action).Action
        if ($action.Risk -ne 'low' -or @($action['Writes'] | Where-Object { $_ }).Count -gt 0 -or -not $steps[0].Parameters.Contains('Path')) { continue }
        # (only files are counted: "how many folders in C:\Temp?" is not answered by its files)
        if (-not $steps[0].Parameters.Contains('Kind')) {
            $files = @($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { $_['Which'] } | ForEach-Object { $_['Which']['Nouns'] } | Select-Object -Unique)
            $read = @((Get-LambekFormModel -Language $language).ReadText($rest) | ForEach-Object { (ConvertTo-LambekNormalizedText -Text "$($_.Lemma)"), (ConvertTo-LambekNormalizedText -Text "$($_.Form)") })
            if (@($read | Where-Object { $_ -in $files }).Count -eq 0) { continue }
        }
        $plan.Original = $Text
        return $plan
    }
}
