function ConvertTo-LambekComparisonFact {
    param([pscustomobject] $Sentence, [pscustomobject] $Item, [string] $Language)

    # A sentence of the message, kept as a thing told, said back as it was said
    $form = Get-LambekComparisonForm -Item $Item
    # (a correction is kept without the words that take back, "non, en fait": what it says, as it said it)
    $text = $Sentence.Original
    if ($Sentence.PSObject.Properties['Correcting'] -and $Sentence.Correcting -and $Item.Said) { $text = $Item.Said }
    return [pscustomobject]@{
        Action     = 'verb:comparison'
        Parameters = [ordered]@{}
        What       = $text
        Agent      = 'other'
        Name       = ''
        Wish       = $false
        Time       = $null
        Day        = $null
        Told       = $null
        Text       = $text
        Said       = $null
        Language   = $Language
        Hash       = $null
        Negated    = $false
        Core       = "$form|"
        Form       = $form
        Joined     = $text
    }
}
