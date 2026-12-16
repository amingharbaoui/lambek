function ConvertTo-LambekSpoken {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language,

        # "tu" when the user says tu, "vous" by default
        [ValidateSet('vous', 'tu')]
        [string] $Register = 'vous'
    )

    # The rules of the language on what Lambek says: contractions, elisions, agreement, plural after a number.
    # Quotes, paths and names are never touched
    if (-not $Text) { return $Text }
    $dictionary = Get-LambekDictionary -Language $Language
    $spoken = [LambekSpeech]::Polish($Text, $Language, $dictionary)
    if ($Language -eq 'fr' -and $Register -eq 'tu' -and $dictionary) { $spoken = [LambekSpeech]::Familiar($spoken, $dictionary) }
    return $spoken
}
