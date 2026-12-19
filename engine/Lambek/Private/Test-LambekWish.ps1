function Test-LambekWish {
    # Whether a message names an action to do: a verb its treebanks read as an infinitive, opening the message or
    # tied to a verb before it ("je veux ecouter du jazz", "can you play that", "passer en mode nuit"). Only the words
    # that may stand between them are passed over (a pronoun, a particle, an adverb, an adposition): one tied to a noun
    # or an adjective ("j'ai peur de rater", "I'm afraid to fail") names no action asked
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $false }
    $readings = @($model.ReadText($Text) | Where-Object { "$($_.Upos)" -ne 'PUNCT' })
    for ($index = 0; $index -lt $readings.Count; $index++) {
        $reading = $readings[$index]
        if ("$($reading.Upos)" -ne 'VERB' -or "|$($reading.Feats)|" -notmatch '\|VerbForm=Inf\|') { continue }
        $before = $index - 1
        while ($before -ge 0 -and "$($readings[$before].Upos)" -in 'PRON', 'PART', 'ADV', 'ADP') { $before-- }
        if ($before -lt 0 -or "$($readings[$before].Upos)" -in 'VERB', 'AUX') { return $true }
    }
    return $false
}
