function Format-LambekConcept {
    param([string[]] $Attribute, [string[]] $Value)

    # "Type=.jpg, Folder=C:\Photos": only what the hypothesis fixes; "any" when it fixes nothing
    $parts = for ($i = 0; $i -lt $Attribute.Count; $i++) {
        if ($Value[$i] -ne [LambekConceptTree]::Root) { "$($Attribute[$i])=$($Value[$i])" }
    }
    if (@($parts).Count -eq 0) { return [LambekConceptTree]::Root }
    return (@($parts) -join ', ')
}
