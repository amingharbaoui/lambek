function ConvertTo-LambekCountFact {
    param([pscustomobject] $Sentence, [pscustomobject] $Item, [string] $Language)

    # A sentence of the message saying how many, kept as a thing told and said back as it was said
    $form = ConvertTo-LambekCountForm -Item $Item
    return [pscustomobject]@{
        Action     = 'verb:count'
        Parameters = [ordered]@{}
        What       = $Sentence.Original
        Agent      = 'other'
        Name       = ''
        Wish       = $false
        Time       = $null
        Day        = $null
        Told       = $null
        Text       = $Sentence.Original
        Said       = $null
        Language   = $Language
        Hash       = $null
        Negated    = $false
        Core       = "$form|"
        Form       = $form
        Joined     = $Sentence.Original
    }
}
