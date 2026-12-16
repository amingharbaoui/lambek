function Get-LambekOriginalText {
    param(
        [string] $Text,
        [string[]] $Words
    )

    # The words as the user typed them, with their case
    $pattern = ($Words | ForEach-Object { [regex]::Escape($_) }) -join '\W+'
    $found = [regex]::Match($Text, $pattern, 'IgnoreCase')
    if ($found.Success) { return $found.Value }
    return $Words -join ' '
}
