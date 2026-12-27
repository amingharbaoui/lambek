function Get-LambekJoinedPronoun {
    # The pronouns a language writes joined to the end of a verb, with no mark between them ("copialos", "copiali"),
    # the longest first: those its treebanks were cut at, often enough, by the forms model of the language (never a
    # list written by hand). Nothing for a language that keeps them apart, or joins them with a hyphen
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    if (-not $script:JoinedPronouns.ContainsKey($Language)) {
        $seen = @{}
        $model = Get-LambekFormModel -Language $Language
        $pronouns = @((Get-LambekLexicon -Language $Language).FollowUp['Pronouns'])
        if ($model) {
            foreach ($form in $model.Contractions.Keys) {
                $parts = @("$($model.Contractions[$form])".Split(' ', [StringSplitOptions]::RemoveEmptyEntries))
                if ($parts.Count -ne 2 -or $form -match '[^\p{L}]') { continue }
                $last = ConvertTo-LambekNormalizedText -Text $parts[1]
                if ($last.Length -ge 2 -and $last -in $pronouns -and (ConvertTo-LambekNormalizedText -Text $form).EndsWith($last)) { $seen[$last] = 1 + $seen[$last] }
            }
        }
        $script:JoinedPronouns[$Language] = @($seen.Keys | Where-Object { $seen[$_] -ge 5 } | Sort-Object @{ Expression = 'Length'; Descending = $true }, @{ Expression = { $_ } })
    }
    return $script:JoinedPronouns[$Language]
}
