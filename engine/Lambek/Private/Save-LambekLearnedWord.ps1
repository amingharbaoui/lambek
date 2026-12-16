function Save-LambekLearnedWord {
    $folder = Split-Path -Path $script:LearnedPath -Parent
    if ($folder -and -not (Test-Path -LiteralPath $folder)) { New-Item -Path $folder -ItemType Directory -Force | Out-Null }

    # Sorted, so the same words always give the same file
    $data = [ordered]@{}
    foreach ($language in @($script:LearnedWords.Keys | Sort-Object)) {
        $words = [ordered]@{}
        foreach ($word in @($script:LearnedWords[$language].Keys | Sort-Object)) { $words[$word] = $script:LearnedWords[$language][$word] }
        if ($words.Count -gt 0) { $data[$language] = $words }
    }
    Set-Content -LiteralPath $script:LearnedPath -Value ($data | ConvertTo-Json -Depth 3) -Encoding utf8
}
