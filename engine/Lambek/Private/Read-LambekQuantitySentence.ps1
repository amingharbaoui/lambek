function Read-LambekQuantitySentence {
    param([string] $Sentence, [string] $Language, [switch] $Question, [switch] $Listener)

    # One sentence of a problem of quantities: a question, a sum, a ratio, a difference, or a value
    $lexicon = Get-LambekLexicon -Language $Language
    $problems = $lexicon.Dialogue['Problems']
    $alt = { param($list) (@($list | Where-Object { $_ } | Sort-Object { -$_.Length } | ForEach-Object { ConvertTo-LambekPhrasePattern -Phrase $_ }) -join '|') }

    # "combien de chats a Marie ?", "how many years does Paul have?"
    $howMany = @($lexicon.Dialogue['General']['HowMany'])
    if ($Question -or @($howMany | Where-Object { $Sentence -match "(?i)^$(ConvertTo-LambekPhrasePattern -Phrase $_)" }).Count -gt 0) {
        try { $request = ConvertTo-LambekRequest -Text $Sentence -Language $Language } catch { return $null }
        $asked = Get-LambekCountQuestion -Request $request
        if (-not $asked) { return $null }
        return [pscustomobject]@{ Kind = 'question'; Asked = $asked; NounKey = (Get-LambekProblemNoun -Noun "$($asked.Noun)" -Language $Language) }
    }

    # "a eux deux, ils ont 30 ans", "Marie et Paul ont 30 ans en tout", "together they have 12 cats"
    $together = [regex]::Match($Sentence, "(?i)$(& $alt $problems['Together'])")
    if ($together.Success) {
        $rest = ($Sentence.Remove($together.Index, $together.Length) -replace '\s+', ' ').Trim(' ', ',')
        $match = [regex]::Match($rest, '^(?<who>.+?)\s+\p{L}+\s+(?<n>\S+)\s+(?<noun>\p{L}[\p{L}-]*)$')
        if (-not $match.Success) { return $null }
        $number = Get-LambekProblemNumber -Word $match.Groups['n'].Value -Language $Language
        if ($null -eq $number) { return $null }
        $and = (@($problems['And']) | ForEach-Object { [regex]::Escape($_) }) -join '|'
        $holders = @(foreach ($part in [regex]::Split($match.Groups['who'].Value, "\s*,\s*|\s+(?:$and)\s+")) {
                if (-not $part.Trim()) { continue }
                $holder = Get-LambekProblemHolder -Written $part.Trim() -Language $Language -Listener:$Listener
                if (-not $holder) { return $null }
                $holder
            })
        if ($holders.Count -eq 0 -or (@($holders | Where-Object { $_.Key -eq 'all' }).Count -gt 0 -and $holders.Count -gt 1)) { return $null }
        if ($holders.Count -eq 1 -and $holders[0].Key -ne 'all') { return $null }
        return [pscustomobject]@{ Kind = 'sum'; Holders = $holders; Number = $number; Noun = $match.Groups['noun'].Value; NounKey = (Get-LambekProblemNoun -Noun $match.Groups['noun'].Value -Language $Language) }
    }

    # "Marie a 3 fois plus de chats que Paul", "Paul has 2 times fewer cats than Marie"
    foreach ($kind in 'Times', 'TimesFewer') {
        $match = [regex]::Match($Sentence, "(?i)^(?<head>.+?)\s+(?<k>\S+)\s+(?:$(& $alt $problems[$kind]))\s*(?<noun>\p{L}[\p{L}-]*)\s+(?:$(& $alt $problems['Than']))\s*(?<b>.+)$")
        if (-not $match.Success) { continue }
        $factor = Get-LambekProblemNumber -Word $match.Groups['k'].Value -Language $Language
        $holding = Read-LambekHolding -Sentence "$($match.Groups['head'].Value) 2 $($match.Groups['noun'].Value)" -Language $Language -Listener:$Listener
        $other = Get-LambekProblemHolder -Written $match.Groups['b'].Value.Trim() -Language $Language -Listener:$Listener
        if ($null -eq $factor -or -not $holding -or -not $other -or $other.Key -eq 'all') { return $null }
        return [pscustomobject]@{ Kind = 'ratio'; Holder = $holding.Holder; Other = $other; Number = $factor; Fewer = ($kind -eq 'TimesFewer'); Noun = $match.Groups['noun'].Value; NounKey = $holding.NounKey }
    }

    # "Marie a 2 ans de plus que Paul", "I have 3 cats fewer than my sister"
    foreach ($kind in 'More', 'Fewer') {
        $match = [regex]::Match($Sentence, "(?i)^(?<head>.+?)\s+(?<n>\S+)\s+(?<noun>\p{L}[\p{L}-]*)\s+(?:$(& $alt $problems[$kind]))\s*(?<b>.+)$")
        if (-not $match.Success) { continue }
        $holding = Read-LambekHolding -Sentence "$($match.Groups['head'].Value) $($match.Groups['n'].Value) $($match.Groups['noun'].Value)" -Language $Language -Listener:$Listener
        $other = Get-LambekProblemHolder -Written $match.Groups['b'].Value.Trim() -Language $Language -Listener:$Listener
        if (-not $holding -or -not $other -or $other.Key -eq 'all') { return $null }
        return [pscustomobject]@{ Kind = 'difference'; Holder = $holding.Holder; Other = $other; Number = $holding.Number; Fewer = ($kind -eq 'Fewer'); Noun = $holding.Noun; NounKey = $holding.NounKey }
    }

    # "Paul a 14 ans"
    $holding = Read-LambekHolding -Sentence $Sentence -Language $Language -Listener:$Listener
    if (-not $holding) { return $null }
    return [pscustomobject]@{ Kind = 'value'; Holder = $holding.Holder; Number = $holding.Number; Noun = $holding.Noun; NounKey = $holding.NounKey }
}
