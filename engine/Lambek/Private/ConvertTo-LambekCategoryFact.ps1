function ConvertTo-LambekCategoryFact {
    param([pscustomobject] $Sentence, [pscustomobject] $Item, [string] $Language)

    # A sentence of the message, kept as a thing told, in the shape of every thing told; one told of with a pronoun is
    # kept with the name it stands for too, so that it reads alone after ("Il est noir" is "Tom est noir")
    $signature = Get-LambekCategorySignature -Item $Item
    $said = $null
    if ($Item.PSObject.Properties['Pronoun'] -and $Item.Pronoun) {
        $said = ([regex] "(?i)(?<![\p{L}])$([regex]::Escape("$($Item.Pronoun)"))(?![\p{L}])").Replace("$($Sentence.Original)", "$($Item.Written.Subject)", 1)
    }
    $fact = [pscustomobject]@{
        Action     = 'verb:category'
        Parameters = [ordered]@{}
        What       = $Sentence.Original
        Agent      = 'other'
        Name       = ''
        Wish       = $false
        Time       = $null
        Day        = $null
        Told       = $null
        Text       = $(if ($said) { $said } else { $Sentence.Original })
        Said       = $said
        Language   = $Language
        Hash       = $null
        Negated    = $false
        Core       = "category($signature)|"
        Form       = "category($signature)"
    }
    if ($Sentence.PSObject.Properties['Joined'] -and $Sentence.Joined) { $fact | Add-Member -NotePropertyName Joined -NotePropertyValue "$($Sentence.Joined)" }
    if ($Sentence.PSObject.Properties['Group'] -and $Sentence.Group) { $fact | Add-Member -NotePropertyName Group -NotePropertyValue "$($Sentence.Group)" }
    return $fact
}
