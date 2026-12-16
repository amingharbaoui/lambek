function Get-LambekSaidFor {
    param([string] $Text, [pscustomobject] $Resolved)

    # The sentence with the pronoun in the place of the one it stands for: the first time it is said, as it was written
    $pattern = '(?i)(?<![\p{L}])' + [regex]::Escape($Resolved.Pronoun) + '(?![\p{L}])'
    return ([regex] $pattern).Replace($Text, $Resolved.Antecedent.Replace('$', '$$'), 1)
}
