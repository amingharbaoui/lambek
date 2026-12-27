function Resolve-LambekPointing {
    # "Seulement ceux qui sont arretes" after "montre les services": the request of the plan with what is said of the
    # things pointed at put after it ("montre les services qui sont arretes"), read as any other. Kept only when it is the
    # same action, whole, with every value it had and at least one more. Nothing otherwise
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    if ($Plan.Status -ne 'Ready' -or @($Plan.Steps).Count -ne 1 -or -not $Plan.Original) { return }
    $pronouns = @((Get-LambekLexicon -Language $Language).FollowUp['Pronouns'])
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return }
    $words = @([regex]::Matches($Text, '\p{L}+'))
    for ($i = 0; $i -lt $words.Count - 1; $i++) {
        $word = ConvertTo-LambekNormalizedText -Text $words[$i].Value
        if ($word -in $pronouns -and (Test-LambekPointingWord -Word $word -Language $Language)) {
            $rest = $Text.Substring($words[$i].Index + $words[$i].Length).Trim()
            $read = New-LambekPlan -Text "$("$($Plan.Original)".Trim().TrimEnd('.', '!')) $rest"
            $before = @($Plan.Steps)[0]
            $after = @($read.Steps)
            if ($read.Status -ne 'Ready' -or $after.Count -ne 1 -or $after[0].Action -ne $before.Action -or $after[0].Parameters.Count -le $before.Parameters.Count) { return }
            foreach ($name in $before.Parameters.Keys) {
                if (-not $after[0].Parameters.Contains($name) -or "$(Format-LambekValue -Value $after[0].Parameters[$name])" -ne "$(Format-LambekValue -Value $before.Parameters[$name])") { return }
            }
            return $read
        }
        # (only an adverb may come before it: "only those", "seulement ceux"; "Paul aime ceux ..." is something told)
        if ("$(@($model.Read([string[]] @($words | ForEach-Object { $_.Value })))[$i].Upos)" -ne 'ADV') { return }
    }
}
