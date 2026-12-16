function ConvertFrom-LambekLogic {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    # Clauses end with a dot; % starts a comment; strings are in double quotes, "" for a quote inside
    # (no backslash escapes, so paths like "C:\Temp\" keep their backslashes)
    # The clauses are LambekClause objects, and the engine that runs them is LambekLogic (Native/Lambek.cs)
    $clauses = [System.Collections.Generic.List[LambekClause]]::new()
    $clean = [regex]::Replace($Text, '"(?:[^"]|"")*"|%[^\n]*', { param($m) if ($m.Value.StartsWith('%')) { '' } else { $m.Value } })
    foreach ($match in [regex]::Matches($clean, '(?s)((?:"(?:[^"]|"")*"|[^."])+)\.')) {
        $clause = $match.Groups[1].Value.Trim()
        if (-not $clause) { continue }
        $parts = $clause -split ':-', 2
        $head = ConvertFrom-LambekLiteral -Text $parts[0]
        $body = @()
        if ($parts.Count -gt 1) {
            $body = @(foreach ($literal in [regex]::Matches($parts[1], '(?:not\s+)?[a-z_][\w]*\s*\((?:"(?:[^"]|"")*"|[^)"])*\)')) { ConvertFrom-LambekLiteral -Text $literal.Value })
        }
        $clauses.Add([LambekClause]::new($head, [LambekLiteral[]] $body))
    }
    return , $clauses
}
