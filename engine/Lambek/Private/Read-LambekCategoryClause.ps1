function Read-LambekCategoryClause {
    param(
        [string] $Sentence,
        [string] $Language,
        # Said after a condition, with its verb first: "wenn Rex ein Hund ist, bellt Rex"
        [switch] $Fronted
    )

    # One sentence inside another, as a thing told: read as it is; else, its verb said last ("dass Rex eine Katze ist",
    # "als Rex een hond is") is read where a sentence alone says it, after the one it is about; else, said after a
    # condition with its verb first, read as the question it is written as, and taken as told
    $told = 'is', 'isnot', 'does', 'doesnot', 'all', 'no', 'some', 'somenot'
    $sentence = ($Sentence.Trim() -replace '[.!?;]+$', '').Trim()
    if (-not $sentence) { return $null }
    $read = Read-LambekCategoryTagged -Sentence $sentence -Language $Language
    if ($read -and $read.Kind -in $told) { return $read }
    $words = @($sentence -split '\s+' | Where-Object { $_ })
    if ($words.Count -ge 3) {
        $model = Get-LambekFormModel -Language $Language
        $last = $(if ($model) { @($model.Read([string[]] $words))[-1] } else { $null })
        if ($last -and "$($last.Upos)" -in 'VERB', 'AUX') {
            for ($k = 1; $k -lt $words.Count - 1; $k++) {
                $moved = @($words[0..($k - 1)]) + @($words[-1]) + @($words[$k..($words.Count - 2)])
                $read = Read-LambekCategoryTagged -Sentence ($moved -join ' ') -Language $Language
                if ($read -and $read.Kind -in $told) { return $read }
            }
        }
    }
    if ($Fronted) {
        $read = Read-LambekCategoryTagged -Sentence $sentence -Language $Language -Question
        if ($read -and $read.Kind -in 'askis', 'askdoes' -and $read.Individual) {
            $read.Kind = $read.Kind.Substring(3)
            return $read
        }
    }
    return $null
}
