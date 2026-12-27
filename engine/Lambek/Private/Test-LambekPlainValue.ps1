function Test-LambekPlainValue {
    param([string] $Text)

    # A short name like "exemple" or "rapport final", not a question or a sentence in any language
    if ($Text.Contains('?')) { return $false }
    $parts = @((ConvertTo-LambekNormalizedText -Text $Text) -split '[^\p{L}\p{N}.\-_]+' | Where-Object { $_ })
    if ($parts.Count -eq 0 -or $parts.Count -gt 3) { return $false }
    foreach ($language in Get-LambekAvailableLanguage) {
        $lexicon = Get-LambekLexicon -Language $language
        foreach ($part in $parts) {
            if ($lexicon.StopWords.Contains($part) -or $lexicon.TalkWords.Contains($part)) { return $false }

            # An action word starts a new request: its type holds the sentence type s
            $word = $part
            if ($lexicon.BaseForms.ContainsKey($part)) { $word = $lexicon.BaseForms[$part] }
            foreach ($pack in $script:Packs.Values) {
                if (-not $pack.Words.ContainsKey($language) -or -not $pack.Words[$language].ContainsKey($word)) { continue }
                if (@($pack.Words[$language][$word]) -match '(^|\s)s(\s|$)') { return $false }
            }
        }
        # (so does a verb in another of its forms, with something after it: "starte ihn neu" is no name)
        if ($parts.Count -gt 1 -and (Test-LambekActionVerb -Word "$(@((ConvertTo-LambekRequest -Text $parts[0] -Language $language).Words)[0])")) { return $false }
    }
    return $true
}
