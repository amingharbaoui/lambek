function Test-LambekNamed {
    # Whether the word after the noun of a thing can be its name ("el servicio nginx"), for a rule of a pack learned in a
    # language: no word the language says of a thing or of the order ("el servicio activo", "den Dienst sofort"), and
    # none after an article that says any of them ("un servicio deshabilitado" names no service)
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        # The word, and where it starts in the text
        [Parameter(Mandatory)]
        [string] $Word,

        [Parameter(Mandatory)]
        [int] $Index,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $plain = ConvertTo-LambekNormalizedText -Text $Word
    if ((Get-LambekLearnedSmallWord -Language $Language).Contains($plain) -or (Get-LambekGrammarLexicon -Language $Language).Words.ContainsKey($plain)) { return $false }
    $dictionary = Get-LambekDictionary -Language $Language
    if ($dictionary -and @($dictionary.Lemmas($plain, $Language) | Where-Object { $_.Pos -ne 'n' }).Count -gt 0) { return $false }
    foreach ($suffix in @(Get-LambekMannerSuffix -Language $Language)) { if ($suffix -and $plain.Length -gt $suffix.Length + 2 -and $plain.EndsWith($suffix)) { return $false } }

    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $true }
    $before = @($model.ReadText($Text.Substring(0, $Index)))
    if ($before.Count -ge 2 -and "|$($before[-2].Feats)|" -like '*|Definite=Ind|*') { return $false }
    # (nor a participle or a word that ties: an unknown name is read as anything else)
    $read = @($model.ReadText($Text.Substring(0, $Index) + $Word))[-1]
    return "|$($read.Feats)|" -notlike '*|VerbForm=Part|*' -and "$($read.Upos)" -notin 'ADP', 'PRON', 'DET', 'CCONJ', 'SCONJ', 'PART'
}
