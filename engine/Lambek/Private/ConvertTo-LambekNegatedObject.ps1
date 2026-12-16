function ConvertTo-LambekNegatedObject {
    # What is done to, after a negation: its indefinite article (DET, Definite=Ind) becomes the one the language was seen
    # to put after a negation, cut before the letters it was seen cut before ("des poils": "de poils", "des ailes":
    # "d'ailes"). As it was when the language learned none ("does not have a tail")
    param([string] $Object, [string] $Language)

    $logic = Get-LambekLogicWord -Language $Language
    $model = Get-LambekFormModel -Language $Language
    if (-not $logic -or -not $logic.Negated -or -not $model) { return $Object }
    $found = [regex]::Match($Object, '^(?<space>\s*)(?<article>\S+)\s+(?<rest>\S.*)$')
    if (-not $found.Success) { return $Object }
    # (the words as they are written: "des" read whole, not cut as "de les")
    $words = @($model.Read([string[]] @("$($found.Groups['article'].Value) $($found.Groups['rest'].Value)" -split '\s+')))
    if ($words.Count -lt 2) { return $Object }
    $first = $words[0]
    if ($first.Upos -ne 'DET' -or "|$($first.Feats)|" -notlike '*|Definite=Ind|*') { return $Object }
    $rest = $found.Groups['rest'].Value
    $letter = $rest.Substring(0, 1).ToLowerInvariant()
    if ($logic.Elided.ContainsKey($letter)) { return $found.Groups['space'].Value + $logic.Elided[$letter] + $rest }
    return $found.Groups['space'].Value + $logic.Negated + ' ' + $rest
}
