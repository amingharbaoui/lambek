function Get-LambekOrderNoun {
    # The noun an order acts on, its lemma and how it is said: the first nouns said after its opening verb, the last one of them
    # ("Create a new output directory in ...": "directory"), read with the forms model of the language. Nothing when a
    # preposition, another verb or a sign comes before any noun ("Search for files", "Move to the end")
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $model = Get-LambekFormModel -Language $Language
    if (-not $model -or -not $Text) { return }
    $words = @($model.ReadText($Text))
    $noun = $null
    # (the opening word is the verb, whatever the model reads it as: "List" and "Copy" open an order more than a noun)
    for ($i = 1; $i -lt $words.Count; $i++) {
        $upos = "$($words[$i].Upos)"
        if ($upos -in 'NOUN', 'PROPN') { $noun = $words[$i]; continue }
        if ($noun) { break }
        if ($upos -notin 'DET', 'ADJ', 'NUM', 'ADV', 'PRON') { return }
    }
    if (-not $noun) { return }
    $lemma = ConvertTo-LambekNormalizedText -Text $(if ($noun.Lemma) { "$($noun.Lemma)" } else { "$($noun.Form)" })
    if ($lemma -match '^\p{L}[\p{L}-]+$') { [pscustomobject]@{ Lemma = $lemma; Form = "$($noun.Form)" } }
}
