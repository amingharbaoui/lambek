function ConvertTo-LambekConceptTable {
    param([string[]] $Attribute, [string[]] $Value)

    # A hypothesis as a table: attribute = value
    $table = [ordered]@{}
    for ($i = 0; $i -lt $Attribute.Count; $i++) { $table[$Attribute[$i]] = $Value[$i] }
    return $table
}
