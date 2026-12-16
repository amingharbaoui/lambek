function Get-LambekProblemSaid {
    param([pscustomobject] $Item, [string] $Language, [switch] $Place)

    # A sentence of the problem said back, turned to the other side ("j'ai" is "vous avez"), kept only when reading it
    # again gives the same; otherwise quoted as it was written
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    if ($Place) { return "$($Item.Original)".TrimEnd('.') + '.' }
    $sentence = ConvertTo-LambekOtherSide -Text "$($Item.Original)" -Language $Language -Register 'vous'
    if ($sentence) {
        $problems = (Get-LambekLexicon -Language $Language).Dialogue['Problems']
        $again = $sentence.TrimEnd('.')
        foreach ($rule in @($problems['Rewrite'])) { $again = [regex]::Replace($again, $rule[0], $rule[1]) }
        $read = Read-LambekQuantitySentence -Sentence $again -Language $Language -Listener
        if ($read -and (Get-LambekQuantitySignature -Item $read) -eq (Get-LambekQuantitySignature -Item $Item)) { return $sentence }
    }
    return ($say['Quote'] -f "$($Item.Original)".Trim()) + '.'
}
