function Test-LambekSaysSpeaker {
    [CmdletBinding()]
    [OutputType([bool])]
    param([string] $Text, [string] $Language)

    # Whether a sentence says something of the one who says it, as its forms model reads it: a pronoun, a possessive
    # or a verb tagged for the first person ("ik", "mein", "soy")
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $false }
    $words = @([regex]::Matches($Text, '[\p{L}]+') | ForEach-Object { $_.Value })
    if ($words.Count -eq 0) { return $false }
    # (a word read so that its treebanks never saw so is not taken for one: "Nemo", a name read as a verb)
    return @($model.Read([string[]] $words) | Where-Object {
            $found = $null
            "$($_.Upos)" -in 'PRON', 'DET', 'VERB', 'AUX' -and "|$($_.Feats)|" -match '\|Person=1\|' -and
            $model.Tags.TryGetValue("$($_.Form)".ToLowerInvariant(), [ref] $found) -and @($found | Where-Object { "|$_|" -match '\|Person=1\|' }).Count -gt 0
        }).Count -gt 0
}
