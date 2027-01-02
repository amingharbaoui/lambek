function Resolve-LambekExpression {
    param([string] $Text, [string] $Plain, [hashtable] $Calculate, [string] $Language)

    # "combien font 3/7 + 2/5", "solve x^2 - 5x + 6 = 0", or the expression alone ("2^10 - 1")
    $expression = $null
    $words = " $($Plain -replace '\s+', ' ') "
    foreach ($phrase in @($Calculate.Phrases | Sort-Object Length -Descending)) {
        if ($words.StartsWith(" $phrase ")) {
            $expression = $words.Substring($phrase.Length + 2)
            # "divisez 200 par 4": the order says the operation, "par" stands for it
            if ($Calculate.ContainsKey('Imperatives') -and $Calculate['Imperatives'].Contains($phrase)) {
                $expression = [regex]::Replace($expression, "(?<!\p{L})$([regex]::Escape($Calculate['By']))(?!\p{L})", " $($Calculate['Imperatives'][$phrase]) ")
            }
            break
        }
    }
    # "trouve x tel que 4x - 7 = 9", "find x such that 2x = 6": the equation after the unknown it names
    $such = @($Calculate['SuchThat'] | Where-Object { $_ } | ForEach-Object { [regex]::Escape((ConvertTo-LambekNormalizedText -Text $_)) }) -join '|'
    if ($null -eq $expression -and $such) {
        $named = [regex]::Match($Plain.Trim(), "^(?:\p{L}+\s+)?\p{L}\s+(?:$such)\s+(?<equation>[^=]+=[^=]+)$")
        if ($named.Success) { $expression = $named.Groups['equation'].Value }
    }
    # ("12 x 13": between two numbers, x multiplies; "2+2 ?" and "12 x 13 =" ask the same)
    $times = '(?<=\d)\s*[xX\u00D7]\s*(?=\d)'
    $shown = [regex]::Replace(($Text.Trim() -replace '(?<=[\d)])\s*(?:=\s*)?\?*\s*$', ''), $times, ' * ')
    $alone = $shown -match '^[\s\d.,+\-*/^()=%!xX\u00D7\u00F7\u00B2\u00B3\u221A]+$' -and $shown -match '[\d]' -and $shown -match '[+\-*/^=%!\u00D7\u00F7\u00B2\u00B3\u221A]'
    # "racine carree de 144", "3 fois 4": an operation said in words, and nothing else said
    $spoken = $false
    if ($null -eq $expression -and -not $alone) {
        $read = " $([LambekNumberWords]::Digitize($Plain, $Language)) "
        foreach ($pair in @($Calculate.Operators.GetEnumerator() | Sort-Object { -$_.Key.Length })) {
            $next = [regex]::Replace($read, "(?i)(?<!\p{L})$([regex]::Escape($pair.Key))(?!\p{L})", " $($pair.Value) ")
            if ($next -cne $read) { $spoken = $true; $read = $next }
        }
        $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
        $articles = @(if ($dialogue) { $dialogue['Articles'] })
        $read = [regex]::Replace($read, '(?<!\p{L})\p{L}+(?!\p{L})', { param($word) if ($word.Value -in $articles) { '' } else { $word.Value } })
        if (-not $spoken -or $read -notmatch '\d' -or $read -notmatch '^(?:sqrt|[\s\d.,+\-*/^()%?])+$') { return $null }
        $expression = $read
    }
    if ($null -eq $expression) { $expression = $shown }
    if ($expression -notmatch '=\s*\S') { $expression = [regex]::Replace(($expression -replace '(?<=[\d)])\s*=\s*\??\s*$', ''), $times, ' * ') }

    # Numbers written in words become digits ("trois plus quatre"), then words that mean an operation,
    # then the question marks and the small words around it go (an exclamation mark right after a number is a factorial)
    $expression = [LambekNumberWords]::Digitize($expression, $Language)
    $expression = $expression.Trim() -replace '(?<![\d)])[?.!\s]+$', '' -replace '\s*[?.]+$', ''
    # Between two numbers only an operation can stand: a word one typing slip from exactly one of them is it ("12 foi 7")
    $operations = @($Calculate.Operators.Keys | Where-Object { $_ -match '^\p{L}{3,}$' })
    $expression = [regex]::Replace($expression, '(?<=\d\s+)\p{L}{3,}(?=\s+\d)', {
            param($word)
            $typed = $word.Value.ToLowerInvariant()
            if ($typed -in $operations) { return $word.Value }
            $near = @($operations | Where-Object { [LambekMeasure]::EditDistance($typed, $_) -eq 1 })
            if ($near.Count -eq 1) { return $near[0] }
            return $word.Value
        })
    foreach ($pair in @($Calculate.Operators.GetEnumerator() | Sort-Object { -$_.Key.Length })) { $expression = [regex]::Replace($expression, "(?i)(?<!\p{L})$([regex]::Escape($pair.Key))(?!\p{L})", $pair.Value) }
    $expression = $expression -replace '(?<=\d)\s*%\s*(?:de|of)\s+', '% * '
    $expression = $expression -replace '^\s*(?:[:=]\s*)', ''
    $lexicon = Get-LambekLexicon -Language $Language
    $articles = @(if ($lexicon.Dialogue) { $lexicon.Dialogue['Articles'] })
    $expression = [regex]::Replace($expression, '(?<![\p{L}])\p{L}{2,}(?![\p{L}])', { param($word) if ($lexicon.StopWords.Contains($word.Value.ToLowerInvariant()) -or $word.Value -in $articles -or $word.Value -in 'sqrt') { if ($word.Value -eq 'sqrt') { 'sqrt' } else { '' } } else { $word.Value } })
    if ($expression -notmatch '\d' -or $expression -match '(?!sqrt)[\p{L}]{2,}' -and $expression -notmatch '^[^\p{L}]*(?:sqrt[^\p{L}]*)+$') { return $null }

    # Where the decimal sign is a dot, a comma between digits groups thousands ("1,000 * 3")
    if ($lexicon.Answer.Units['Decimal'] -eq '.') { $expression = $expression -replace '(?<=\d),(?=\d{3}(?!\d))', '' }

    $answer = $lexicon.Answer.Math
    # One equation with two unknowns or more ("x + y = 10"): a family of solutions, each unknown by the others
    if ($expression -match '^[^=]+=[^=]+$') {
        try {
            $sides = $expression -split '='
            $letters = @([LambekAlgebra]::Letters([LambekAlgebra]::Parse("($($sides[0])) - ($($sides[1]))")))
            if ($letters.Count -gt 1) {
                $system = [LambekLinear]::Solve([string[]] @($expression))
                if ($system.Kind -eq 'none') { return $answer.SystemNone }
                $pairs = for ($k = 0; $k -lt $system.Letters.Count; $k++) { if ($system.Values[$k] -ne $system.Letters[$k]) { "$($system.Letters[$k]) = $($system.Values[$k])" } }
                return $answer.SystemMany -f ($pairs -join ', '), ($system.Free -join ', ')
            }
        }
        catch { Write-Verbose "Not one linear equation: $($_.Exception.Message)" }
    }
    try { $result = [LambekMath]::Evaluate($expression) }
    catch {
        # (words that make no calculation after all are not one)
        if ($spoken) { return $null }
        $message = $_.Exception.Message
        if ($_.Exception.InnerException) { $message = $_.Exception.InnerException.Message }
        return $answer.Error -f $message
    }
    if ($result.Kind -eq 'equation') {
        if ($result.Note -eq 'always') { return $answer.Always }
        if ($result.Note -eq 'never') { return $answer.Never }
        if ($result.Note -eq 'complex') { return $answer.Complex }
        # Roots found only by Sturm's theorem come as "~1.3247": said apart, as certified approximations
        $close = @($result.Roots | Where-Object { $_.StartsWith('~') } | ForEach-Object { Format-LambekNumber -Number $_.Substring(1) -Language $Language })
        if ($close.Count -gt 0 -and $close.Count -eq @($result.Roots).Count) {
            return Format-LambekPlural -Template $answer.RootsAbout -Language $Language -Values @($close.Count, $result.Exact, ($close -join $answer.Separator))
        }
        $roots = @($result.Roots | ForEach-Object { if ($_.StartsWith('~')) { "$([char] 0x2248) " + (Format-LambekNumber -Number $_.Substring(1) -Language $Language) } else { Format-LambekNumber -Number $_ -Language $Language } })
        # "a +- b" is two roots
        $count = $roots.Count + @($roots | Where-Object { $_ -match '\u00B1' }).Count
        $said = Format-LambekPlural -Template $answer.Roots -Language $Language -Values @($count, $result.Exact, ($roots -join $answer.Separator))
        if ($result.Note) { $said += ' ' + ($answer.About -f (Format-LambekNumber -Number ($result.Note -replace '^\u2248 ', '') -Language $Language)) }
        # Each exact root put back in the equation: the answer is checked, not believed
        $checks = @(foreach ($root in @($result.Roots)) {
                if ($root -notmatch '^-?\d+(?:/\d+)?$') { continue }
                Get-LambekEquationCheck -Expression $expression -Values @{ $result.Exact = $root } -Language $Language
            })
        if ($answer.Check -and $checks.Count -gt 0 -and $checks.Count -eq @($result.Roots).Count -and $checks -notcontains $null) { $said += "`n" + ($answer.Check -f ($checks -join ' ; ')) }
        return $said
    }
    # The calculation said back as it was read, then its value
    $said = (($expression -replace '\s+', '' -replace '\u00D7', '*') -replace '\*', " $([char] 0x00D7) " -replace '(?<=[\d)])([+\-/])(?=[\d(s])', ' $1 ' -replace 'sqrt', [string] [char] 0x221A).Trim()
    $said = Format-LambekNumber -Number $said -Language $Language
    $exact = Format-LambekNumber -Number $result.Exact -Language $Language
    $decimal = Format-LambekNumber -Number $result.Decimal -Language $Language
    if ($result.Exact -eq $result.Decimal) { return $answer.Value -f $said, $exact }
    if ($result.DecimalIsExact) { return $answer.ValueExact -f $said, $exact, $decimal }
    return $answer.ValueAbout -f $said, $exact, $decimal
}
