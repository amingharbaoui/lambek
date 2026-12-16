function ConvertTo-LambekNumber {
    param([string] $Text)

    $clean = $Text -replace ',', '.'
    return [double]::Parse($clean, [cultureinfo]::InvariantCulture)
}
