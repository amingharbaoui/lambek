function Resolve-LambekConversion {
    param([string] $Text, [hashtable] $Calculate, [string] $Language)

    # "convertis 12 km en miles", "100 F in celsius", "3 Go en Mo"
    $units = $Calculate.Units
    $names = ($units.Keys | Sort-Object Length -Descending | ForEach-Object { [regex]::Escape($_) }) -join '|'
    # The whole question is the conversion ("convert 12 km to miles?"), never a part of a request on files
    # ("older than 30 days in C:\Temp" is not days into Celsius)
    $asks = @($Calculate.Phrases) + @('convert', 'converts', 'convertis', 'convertir', 'conversion', 'de') | ForEach-Object { [regex]::Escape($_) }
    $pattern = "^\s*(?:(?:$($asks -join '|'))\s+)*(?<n>-?\d+(?:[.,]\d+)?)\s*(?<from>$names)\s+(?:$($Calculate.Into -join '|'))\s+(?<to>$names)\s*[?.!]*\s*$"
    $match = [regex]::Match(($Text -replace '\u00B0\s*', ''), "(?i)$pattern")
    if (-not $match.Success) { return $null }
    $from = $units[$match.Groups['from'].Value.ToLowerInvariant()]
    $to = $units[$match.Groups['to'].Value.ToLowerInvariant()]
    $answer = (Get-LambekLexicon -Language $Language).Answer.Math
    $amount = [double]::Parse($match.Groups['n'].Value.Replace(',', '.'), [cultureinfo]::InvariantCulture)
    try { $value = [LambekMath]::Convert($amount, $from, $to) }
    catch { return $answer.Error -f $_.Exception.InnerException.Message }
    $shown = Format-LambekNumber -Number ([math]::Round($value, 4).ToString('0.####', [cultureinfo]::InvariantCulture)) -Language $Language
    # Symbols for the units that have one ("C" with its degree sign, "Go"), the user's words for the others
    $symbols = $answer.Symbols
    $first = $match.Groups['from'].Value
    $second = $match.Groups['to'].Value
    if ($symbols.ContainsKey($from)) { $first = $symbols[$from] }
    if ($symbols.ContainsKey($to)) { $second = $symbols[$to] }
    return $answer.Converted -f (Format-LambekNumber -Number $match.Groups['n'].Value -Language $Language), $first, $shown, $second
}
