function Edit-LambekPatternGroup {
    param([string] $Pattern, [string] $Group, [string] $Inner)

    # Replaces what a named group of a pattern matches, its parentheses counted (escaped ones and classes skipped)
    $start = $Pattern.IndexOf("(?<$Group>")
    if ($start -lt 0) { return $Pattern }
    $open = $start + "(?<$Group>".Length
    $depth = 1
    $inClass = $false
    for ($at = $open; $at -lt $Pattern.Length; $at++) {
        $character = $Pattern[$at]
        if ($character -eq '\') { $at++; continue }
        if ($inClass) { if ($character -eq ']') { $inClass = $false }; continue }
        if ($character -eq '[') { $inClass = $true; continue }
        if ($character -eq '(') { $depth++ }
        elseif ($character -eq ')') {
            $depth--
            if ($depth -eq 0) { return $Pattern.Substring(0, $open) + $Inner + $Pattern.Substring($at) }
        }
    }
    return $Pattern
}
