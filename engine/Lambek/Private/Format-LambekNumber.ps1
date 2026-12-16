function Format-LambekNumber {
    param([string] $Number, [string] $Language)

    # The decimal sign of the language ("0,3" in French)
    $decimal = (Get-LambekLexicon -Language $Language).Answer.Units['Decimal']
    return $Number.Replace('.', $decimal)
}
