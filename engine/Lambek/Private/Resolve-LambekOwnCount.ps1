function Resolve-LambekOwnCount {
    # "combien de fichiers j'ai ?", "j'ai combien de photos ?", "how many files do I have?": how many there are in the
    # folders Lambek was given, said by the list of them. Only when nothing else is said than who has them, and when the
    # user never told how many
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    if ($env:LAMBEK_ACCESS -eq 'open' -or $Text.Length -gt 120) { return $null }
    $language = (ConvertTo-LambekRequest -Text $Text).Language
    $lexicon = Get-LambekLexicon -Language $language
    $finder = Get-LambekFinder -Language $language
    $model = Get-LambekFormModel -Language $language
    if (-not $finder -or -not $model) { return $null }

    $read = @($model.ReadText($Text) | Where-Object { "$($_.Upos)" -ne 'PUNCT' })
    $forms = @($read | ForEach-Object { (ConvertTo-LambekNormalizedText -Text "$($_.Form)").Trim("'", [char] 0x2019) })
    $at = -1
    $after = -1
    foreach ($phrase in @($lexicon.HowMany | Where-Object { $_ })) {
        $said = @("$phrase" -split ' ')
        for ($i = 0; $i -le $forms.Count - $said.Count; $i++) {
            if (($forms[$i..($i + $said.Count - 1)] -join ' ') -eq "$phrase") { $at = $i; $after = $i + $said.Count; break }
        }
        if ($at -ge 0) { break }
    }
    if ($at -lt 0) { return $null }
    # (the small word between how many and the thing: "combien DE fichiers")
    if ($after -lt $read.Count -and "$($read[$after].Upos)" -eq 'ADP') { $after++ }
    if ($after -ge $read.Count) { return $null }
    $noun = $forms[$after]
    if (-not (Test-LambekPackThing -Word $noun -Language $language)) { return $null }
    $base = @(ConvertTo-LambekBaseForm -Tokens @($noun) -Language $language)[0]
    $nouns = Get-LambekNamingNoun -Language $language
    $kinds = @($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { $_.Id -eq $finder.Action } | ForEach-Object { $_.Parameters } | Where-Object { $_.Name -eq 'Kind' } | ForEach-Object { $_.Words.Keys })
    if ($nouns[$base] -ne 'File' -and $base -notin $kinds) { return $null }
    if (Test-LambekToldWord -Word $noun -Language $language) { return $null }

    # Nothing else than the one who speaks, and the verb to have
    $dialogue = $lexicon.Dialogue
    $have = @(if ($dialogue -and $dialogue['General'] -and $dialogue['General']['Logic']) { $dialogue['General']['Logic']['static'] })
    for ($i = 0; $i -lt $read.Count; $i++) {
        if ($i -ge $at -and $i -le $after) { continue }
        $upos = "$($read[$i].Upos)"
        if ($upos -in 'PRON', 'AUX', 'ADV') { continue }
        if ($upos -eq 'VERB' -and "verb:$(ConvertTo-LambekNormalizedText -Text "$($read[$i].Lemma)")" -in $have) { continue }
        return $null
    }

    $plan = New-LambekPlan -Text "$($finder.Verbs[0]) $($read[$after].Form)" -NoRecall -Bare
    if ($plan.Status -ne 'Ready' -or @($plan.Steps).Count -ne 1 -or $plan.Steps[0].Action -ne $finder.Action) { return $null }
    $plan.Original = $Text
    return $plan
}
