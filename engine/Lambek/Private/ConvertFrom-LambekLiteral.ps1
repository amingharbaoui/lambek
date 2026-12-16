function ConvertFrom-LambekLiteral {
    param([string] $Text)

    $text = $Text.Trim()
    $negated = $false
    if ($text -match '^not\s+') { $negated = $true; $text = $text -replace '^not\s+', '' }
    if ($text -notmatch '^(?<name>[a-z_][\w]*)\s*\((?<terms>.*)\)$') { throw "'$Text' is not a literal like name(A, ""b"")." }
    $name = $Matches['name']
    $terms = @(foreach ($term in [regex]::Matches($Matches['terms'], '"(?:[^"]|"")*"|[^,\s]+')) {
            $value = $term.Value
            if ($value.StartsWith('"')) { [string] [char] 0 + $value.Substring(1, $value.Length - 2).Replace('""', '"') }
            # An aggregate of the head: count<X>, sum<X>, min<X>, max<X>
            elseif ($value -match '^(?<op>count|sum|min|max)<(?<var>[A-Z_]\w*)>$') { "#$($Matches['op']):$($Matches['var'])" }
            elseif ([char]::IsUpper($value[0]) -or $value[0] -eq '_') { $value }
            else { [string] [char] 0 + $value }
        })
    return [LambekLiteral]::new($name, [string[]] $terms, $negated)
}
