function Format-LambekFactNumber {
    # A number as the language writes it, in groups ("2 100 000", "2,100,000"); below 10 with its decimals ("0,49")
    param([decimal] $Number, [hashtable] $Facts)

    $group = "$($Facts['Number']['Group'])"
    $point = $(if ($group -eq ',') { '.' } else { ',' })
    if ([math]::Abs($Number) -lt 10 -and $Number -ne [math]::Round($Number)) {
        return ([math]::Round($Number, 2)).ToString('0.##', [cultureinfo]::InvariantCulture).Replace('.', $point)
    }
    return ([math]::Round($Number)).ToString('#,0', [cultureinfo]::InvariantCulture) -replace ',', $group
}
