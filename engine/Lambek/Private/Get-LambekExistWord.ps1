function Get-LambekExistWord {
    param([string] $Language)

    # The words of the language that say something is there, each as its plain words ("il y a", "es gibt", "ci sono")
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    if (-not $general -or -not $general.Contains('Exist')) { return }
    foreach ($phrase in @($general['Exist'])) {
        if (-not $phrase) { continue }
        $words = [string[]] @(ConvertTo-LambekExistToken -Text "$phrase")
        if ($words.Count -gt 0) { , $words }
    }
}
