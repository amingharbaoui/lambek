function Test-LambekPointsBack {
    # Whether a message stands on the one before it by a pronoun of the third person ("restaure-les", "put them back"),
    # as the treebank tagger of its language reads it: an article written the same ("les fichiers") is none
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    $language = (ConvertTo-LambekRequest -Text $Text).Language
    $model = Get-LambekFormModel -Language $language
    if (-not $model) { return $false }
    # (joined to its verb by a hyphen, a pronoun is never an article: "restaure-les")
    $pronouns = @((Get-LambekLexicon -Language $language).FollowUp['Pronouns'])
    if (@([regex]::Matches($Text, '(?<=\p{L}-)\p{L}+(?=\W|$)') | Where-Object { (ConvertTo-LambekNormalizedText -Text $_.Value) -in $pronouns }).Count -gt 0) { return $true }
    # ("restaure les": written apart from its verb, it is no article either when no noun follows)
    $small = @((Get-LambekLexicon -Language $language).FollowUp['Filler'])
    $words = @((ConvertTo-LambekNormalizedText -Text $Text) -split '[^\p{L}\p{N}]+' | Where-Object { $_ -and ($_ -in $pronouns -or $_ -notin $small) })
    if ($words.Count -ge 2 -and $words[-1] -in $pronouns -and (Test-LambekActionVerb -Word "$(@((ConvertTo-LambekRequest -Text $words[-2] -Language $language).Words)[-1])")) { return $true }
    $apart = $Text -replace '(?<=\p{L})-(?:\p{L}-)?(?=\p{L}+(?:\W|$))', ' '
    return @($model.ReadText($apart) | Where-Object { "$($_.Upos)" -eq 'PRON' -and "|$($_.Feats)|" -match '\|Person=3\|' -and "|$($_.Feats)|" -notmatch '\|(?:Poss|Reflex)=Yes\|' }).Count -gt 0
}
