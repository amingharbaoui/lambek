function Get-LambekSurface {
    param([string] $Text, [string[]] $Words)

    # The words as the user typed them, with their accents and capitals
    $marker = [char] 0x2063
    $changed = Get-LambekCorrectedPhrase -Text $Text -Words $Words -With $marker
    $at = $changed.IndexOf($marker)
    if ($at -lt 0) { return $Words -join ' ' }
    $tail = $changed.Length - $at - 1
    return $Text.Substring($at, $Text.Length - $at - $tail)
}
