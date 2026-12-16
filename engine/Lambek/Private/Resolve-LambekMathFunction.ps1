function Resolve-LambekMathFunction {
    param([string] $Plain, [hashtable] $Calculate, [string] $Language)

    # The operation named by the longest phrase of the question, as whole words; what follows it is its argument
    $text = ($Plain -replace '\s+', ' ').Trim()
    $best = $null
    foreach ($entry in $Calculate.Functions.GetEnumerator()) {
        foreach ($phrase in @($entry.Value)) {
            $match = [regex]::Match($text, "(?<![\p{L}\d])$([regex]::Escape($phrase))(?![\p{L}\d])")
            if (-not $match.Success) { continue }
            if (-not $best -or $phrase.Length -gt $best.Phrase.Length) { $best = [pscustomobject]@{ Operation = $entry.Key; Phrase = $phrase; At = $match.Index } }
        }
    }
    if (-not $best) { return $null }
    $before = $text.Substring(0, $best.At).Trim()
    $after = $text.Substring($best.At + $best.Phrase.Length).Trim()
    # The small words of the question around it ("quelle est la", "of", "de") go
    $lead = @($Calculate.Lead | Sort-Object Length -Descending | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $after = ($after -replace "^(?:(?:$lead)\s+)+", '' -replace '\s*[?]+\s*$', '').Trim()
    $before = ($before -replace "^(?:(?:$lead)\s+)+", '' -replace "(?:\s+(?:$lead))+$", '').Trim()
    # A file request is never a calculation ("supprime les fichiers en double")
    if ("$before $after" -match '(?i)\b[a-z]:[\\/]|\\\\|(?<!\w)/\w+/') { return $null }
    $after = [LambekNumberWords]::Digitize($after, $Language)
    $before = [LambekNumberWords]::Digitize($before, $Language)
    $answer = (Get-LambekLexicon -Language $Language).Answer.Math
    $and = @($Calculate.And | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $numbers = @([regex]::Matches("$before $after", '-?\d+') | ForEach-Object { [System.Numerics.BigInteger]::Parse($_.Value) })

    try {
        switch ($best.Operation) {
            { $_ -in 'derivative', 'integral', 'simplify', 'expand' } {
                $expression = $after
                $letter = $null
                $respect = [regex]::Match(" $expression", $Calculate.Respect)
                if ($respect.Success) { $letter = $respect.Groups['v'].Value; $expression = (" $expression").Remove($respect.Index, $respect.Length).Trim() }
                $bounds = $null
                if ($_ -eq 'integral') {
                    $range = [regex]::Match(" $expression", $Calculate.Range)
                    if ($range.Success) { $bounds = @($range.Groups['a'].Value, $range.Groups['b'].Value); $expression = (" $expression").Substring(0, $range.Index).Trim() }
                }
                $expression = ($expression -replace '\s+d([a-z])\s*$', '').Trim()
                if (-not $expression -or $expression -notmatch '[a-z\d]') { return $null }
                $parsed = [LambekAlgebra]::Parse($expression)
                $letters = @([LambekAlgebra]::Letters($parsed))
                if (-not $letter) { $letter = $(if ('x' -in $letters) { 'x' } elseif ($letters.Count -gt 0) { $letters[0] } else { 'x' }) }
                $shown = [LambekAlgebra]::Show([LambekAlgebra]::Simplify($parsed))
                if ($_ -eq 'derivative') { return $answer.Derivative -f $letter, $shown, [LambekAlgebra]::Show([LambekAlgebra]::Derive($parsed, $letter)) }
                if ($_ -eq 'expand') { return $answer.Equal -f $shown, [LambekAlgebra]::Show([LambekAlgebra]::Expand($parsed)) }
                if ($_ -eq 'simplify') {
                    # A quotient of polynomials loses its common factor; any other expression is folded and collected
                    $reduced = [LambekAlgebra]::ReduceFraction($parsed, $letter)
                    if ($null -eq $reduced) { $reduced = [LambekAlgebra]::Simplify($parsed) }
                    return $answer.Equal -f $expression, [LambekAlgebra]::Show($reduced)
                }
                if ($bounds) {
                    $exact = $false
                    $value = [LambekAlgebra]::Definite($parsed, $letter, [LambekAlgebra]::Parse($bounds[0]), [LambekAlgebra]::Parse($bounds[1]), [ref] $exact)
                    $value = $value -replace '^\u2248 ', "$([char] 0x2248) "
                    if ($value -notmatch '^\u2248') { $value = "= $value" }
                    return ($answer.Definite -f $letter, $bounds[0], $bounds[1], $shown, $value) -replace '= =', '=' -replace '= \u2248', "$([char] 0x2248)"
                }
                $primitive = [LambekAlgebra]::Integrate($parsed, $letter)
                if ($null -eq $primitive) { return $answer.NoPrimitive -f $shown }
                return $answer.Primitive -f $letter, $shown, [LambekAlgebra]::Show($primitive)
            }
            'factor' {
                # A whole number into primes, or a polynomial into its rational roots and what is left
                if ($after -match '^\s*(\d+)\s*$') {
                    $n = [System.Numerics.BigInteger]::Parse($Matches[1])
                    return $answer.Factors -f $n, (([LambekNumbers]::Factor($n)) -join " $([char] 0x00D7) ")
                }
                if (-not $after) { return $null }
                $parsed = [LambekAlgebra]::Parse($after)
                $letters = @([LambekAlgebra]::Letters($parsed))
                if ($letters.Count -ne 1) { return $null }
                return $answer.Equal -f [LambekAlgebra]::Show([LambekAlgebra]::Simplify($parsed)), [LambekMath]::FactorPolynomial([LambekAlgebra]::ToPolynomial($parsed, $letters[0]), $letters[0])
            }
            'prime' {
                if ($numbers.Count -ne 1) { return $null }
                # Only of a number asked alone: every other word a small word of the language or one of the words
                # Lambek calculates with ("2011 e un numero primo ?"), never "Bruno Mars ha vinto il suo primo Grammy
                # nel 2011 ?" nor "le premier single des Beatles numero 1"
                $small = Get-LambekLexicon -Language $Language
                $known = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                foreach ($value in @($Calculate.Values)) { foreach ($item in @($value)) { if ($item -is [string]) { foreach ($word in ($item -split '[^\p{L}]+')) { if ($word) { [void] $known.Add($word) } } } elseif ($item -is [System.Collections.IDictionary]) { foreach ($inner in @($item.Values)) { foreach ($phrase in @($inner)) { foreach ($word in ("$phrase" -split '[^\p{L}]+')) { if ($word) { [void] $known.Add($word) } } } } } } }
                $other = @("$before $after" -split '[^\p{L}]+' | Where-Object { $_ -and -not $small.StopWords.Contains($_.ToLowerInvariant()) -and -not $small.GrammarWords.Contains($_.ToLowerInvariant()) -and -not $known.Contains($_) })
                if ($other.Count -gt 0) { return $null }
                $n = $numbers[0]
                $certain = $false
                if ([LambekNumbers]::IsPrime($n, [ref] $certain)) { if ($certain) { return $answer.Prime -f $n } else { return $answer.ProbablePrime -f $n } }
                if ($n -lt 2) { return $answer.NotPrime -f $n, $n }
                return $answer.NotPrime -f $n, (([LambekNumbers]::Factor($n)) -join " $([char] 0x00D7) ")
            }
            { $_ -in 'gcd', 'lcm' } {
                if ($numbers.Count -lt 2) { return $null }
                $value = if ($_ -eq 'gcd') { [LambekNumbers]::Gcd([System.Numerics.BigInteger[]] $numbers) } else { [LambekNumbers]::Lcm([System.Numerics.BigInteger[]] $numbers) }
                $template = if ($_ -eq 'gcd') { $answer.Gcd } else { $answer.Lcm }
                return $template -f ($numbers -join ', '), $value
            }
            'base' {
                # "255 en binaire", "ff en base 10" (a number written in a base: "0x", "0b", or "de base 16")
                $target = $null
                foreach ($word in $Calculate.Bases.Keys) { if ($best.Phrase.EndsWith($word) -or $after -match "^$word\b") { $target = [int] $Calculate.Bases[$word] } }
                if (-not $target -and $after -match '^(\d+)\b') { $target = [int] $Matches[1] }
                if (-not $target) { return $null }
                $source = $before -replace '^.*?(?:(?:convert\w*|ecris|schreibe|escribe|scrivi|schrijf|escreve)\s+)', ''
                $value = $null
                if ($source -match '^(?:0x)([0-9a-f]+)$') { $value = [LambekNumbers]::FromBase($Matches[1], 16) }
                elseif ($source -match '^(?:0b)([01]+)$') { $value = [LambekNumbers]::FromBase($Matches[1], 2) }
                elseif ($source -match '^(-?\d+)$') { $value = [System.Numerics.BigInteger]::Parse($Matches[1]) }
                if ($null -eq $value) { return $null }
                return $answer.Base -f $source, $target, [LambekNumbers]::ToBase($value, $target)
            }
            { $_ -in 'choose', 'arrange' } {
                if ($numbers.Count -ne 2) { return $null }
                # "3 parmi 10", "10 choose 3": the larger is n
                $n = [System.Numerics.BigInteger]::Max($numbers[0], $numbers[1])
                $k = [System.Numerics.BigInteger]::Min($numbers[0], $numbers[1])
                if ($_ -eq 'choose') { return $answer.Choose -f $n, $k, [LambekNumbers]::Choose($n, $k) }
                return $answer.Arrange -f $n, $k, [LambekNumbers]::Arrangements($n, $k)
            }
            { $_ -in 'mean', 'median', 'variance', 'stddev', 'statistics' } {
                $values = @([regex]::Matches($after, '-?\d+(?:[.,]\d+)?(?:/\d+)?(?=\s*(?:[;,]|\s|$))') | ForEach-Object {
                        $parts = $_.Value.Replace(',', '.').Split('/')
                        $q = [LambekRational]::Parse($parts[0])
                        if ($parts.Count -gt 1) { $q = $q / [LambekRational]::Parse($parts[1]) }
                        $q
                    })
                # Decimal commas: in a list "1,5; 2,5" the semicolon separates; "1, 2, 3" is three numbers
                if ($after -notmatch ';') {
                    $values = @([regex]::Matches($after, '-?\d+(?:\.\d+)?(?:/\d+)?') | ForEach-Object {
                            $parts = $_.Value.Split('/')
                            $q = [LambekRational]::Parse($parts[0])
                            if ($parts.Count -gt 1) { $q = $q / [LambekRational]::Parse($parts[1]) }
                            $q
                        })
                }
                if ($values.Count -eq 0) { return $null }
                $stats = [LambekNumbers]::Statistics([LambekRational[]] $values)
                $names = $answer.Statistics
                $keys = switch ($_) {
                    'mean' { @('mean') }
                    'median' { @('median') }
                    'variance' { @('variance', 'samplevariance') }
                    'stddev' { @('stddev', 'samplestddev') }
                    default { @('count', 'sum', 'mean', 'median', 'mode', 'min', 'max', 'range', 'variance', 'stddev', 'samplevariance', 'samplestddev') }
                }
                $lines = foreach ($key in $keys) {
                    if (-not $stats.ContainsKey($key)) { continue }
                    $value = $stats[$key]
                    # A fraction also as a decimal
                    if ($value -match '^-?\d+/\d+$') {
                        $exact = $false
                        $parts = $value.Split('/')
                        $decimal = ([LambekRational]::new([System.Numerics.BigInteger]::Parse($parts[0]), [System.Numerics.BigInteger]::Parse($parts[1]))).Decimal(10, [ref] $exact)
                        $value = "$value $([char] 0x2248) $(Format-LambekNumber -Number $decimal -Language $Language)"
                    }
                    elseif ($value -match '\u2248') { $value = $value -replace '(?<=\u2248 )(\S+)$', { Format-LambekNumber -Number $_.Value -Language $Language } }
                    $answer.Stat -f $names[$key], $value
                }
                return @($lines) -join "`n"
            }
            'words' {
                if ($numbers.Count -ne 1) { return $null }
                return $answer.Words -f $numbers[0], [LambekNumberWords]::Write($numbers[0], $Language)
            }
            'fibonacci' {
                if ($numbers.Count -ne 1) { return $null }
                return $answer.Fibonacci -f $numbers[0], [LambekNumbers]::Fibonacci([int] $numbers[0])
            }
            'totient' {
                if ($numbers.Count -ne 1) { return $null }
                return $answer.Totient -f $numbers[0], [LambekNumbers]::Totient($numbers[0])
            }
            'divisors' {
                if ($numbers.Count -ne 1 -or $numbers[0] -lt 1 -or $numbers[0] -gt 1000000000000) { return $null }
                $n = [long] $numbers[0]
                $small = [System.Collections.Generic.List[long]]::new()
                $large = [System.Collections.Generic.List[long]]::new()
                for ($d = 1L; $d * $d -le $n; $d++) { if ($n % $d -eq 0) { $small.Add($d); if ($d * $d -ne $n) { $large.Insert(0, $n / $d) } } }
                $all = @($small) + @($large)
                return $answer.Divisors -f $n, ($all -join ', '), $all.Count
            }
            'system' {
                # Equations separated by "," ";" or "and" in the language
                $equations = @(($after -split "\s*(?:[;,]|\b(?:$and)\b)\s*") | Where-Object { $_ -match '=' })
                if ($equations.Count -lt 1) { return $null }
                $result = [LambekLinear]::Solve([string[]] $equations)
                if ($result.Kind -eq 'none') { return $answer.SystemNone }
                $pairs = for ($k = 0; $k -lt $result.Letters.Count; $k++) { if ($result.Values[$k] -ne $result.Letters[$k]) { "$($result.Letters[$k]) = $($result.Values[$k])" } }
                if ($result.Kind -eq 'unique') {
                    # Every value put back in every equation
                    $values = @{}
                    for ($k = 0; $k -lt $result.Letters.Count; $k++) { $values[$result.Letters[$k]] = $result.Values[$k] }
                    $checks = @(foreach ($equation in $equations) { Get-LambekEquationCheck -Expression $equation -Values $values -Language $Language })
                    $said = $answer.SystemOne -f ($pairs -join ', ')
                    if ($answer.Check -and $checks.Count -gt 0 -and $checks -notcontains $null) { $said += "`n" + ($answer.Check -f ($checks -join ' ; ')) }
                    return $said
                }
                return $answer.SystemMany -f ($pairs -join ', '), ($result.Free -join ', ')
            }
            { $_ -in 'determinant', 'inverse', 'rank', 'eigen', 'transpose' } {
                # "inverse de 3 modulo 11" is modular arithmetic, not a matrix
                if ($_ -eq 'inverse' -and $after -match '^(-?\d+)\s+(?:mod|modulo|modulus)\s+(\d+)') {
                    return $answer.ModInverse -f $Matches[1], $Matches[2], [LambekNumbers]::ModInverse([System.Numerics.BigInteger]::Parse($Matches[1]), [System.Numerics.BigInteger]::Parse($Matches[2]))
                }
                if ($after -notmatch '[\[(;]|\d\s+\d') { return $null }
                $matrix = [LambekMatrix]::Parse(($after -replace '^[^\[(\d-]*', ''))
                switch ($_) {
                    'determinant' { return $answer.Determinant -f $matrix.Determinant().Exact() }
                    'inverse' { return $answer.Inverse -f $matrix.Inverse().Show() }
                    'rank' { return $answer.Rank -f $matrix.Rank() }
                    'transpose' { return $answer.Transpose -f $matrix.Transpose().Show() }
                    'eigen' {
                        $characteristic = $matrix.Characteristic()
                        $solved = [LambekMath]::Solve($characteristic, 'x')
                        $roots = @($solved.Roots | ForEach-Object { if ($_.StartsWith('~')) { "$([char] 0x2248) " + (Format-LambekNumber -Number $_.Substring(1) -Language $Language) } else { $_ } })
                        if ($solved.Note -eq 'complex' -or $roots.Count -eq 0) { $roots = @($answer.Complex) }
                        return $answer.Eigen -f ($roots -join ', '), [LambekPolynomials]::Show($characteristic, [char] 0x03BB)
                    }
                }
            }
        }
    }
    catch {
        $message = $_.Exception.Message
        if ($_.Exception.InnerException) { $message = $_.Exception.InnerException.Message }
        return $answer.Error -f $message
    }
    return $null
}
