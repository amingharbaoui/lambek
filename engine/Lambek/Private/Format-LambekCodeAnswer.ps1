function Format-LambekCodeAnswer {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Code,

        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    # The answer is in the language of the plan
    $language = 'en'
    $first = @($Plan.Steps | Where-Object { $_.Language } | Select-Object -First 1)
    if ($first.Count -gt 0) { $language = $first[0].Language }
    $answer = (Get-LambekLexicon -Language $language).Answer
    $known = Resolve-LambekCodeLanguage -Name $Code.Language
    $lines = [System.Collections.Generic.List[string]]::new()

    # A step that cannot be a program: no code at all, and the reason
    if ($Code.Unsupported.Count -gt 0) {
        foreach ($step in $Code.Unsupported) { $lines.Add(($answer.CodeUnsupported -f $step.Step, $step.Reason)) }
        return $lines -join "`n"
    }

    # The code between fences longer than any run of backticks inside it
    $longest = 2
    foreach ($run in [regex]::Matches($Code.Code, '`+')) {
        if ($run.Length -gt $longest) { $longest = $run.Length }
    }
    $fence = '`' * ($longest + 1)
    $lines.Add(($answer.Code -f $known.Shown, $Code.FileName))
    $lines.Add("$fence$($known.Fence)")
    $lines.Add($Code.Code.TrimEnd("`n"))
    $lines.Add($fence)

    # Whether the syntax was checked, and by which tool
    $syntax = $Code.Syntax
    if (-not $syntax -or -not $syntax.Checked) {
        $why = ''
        if ($syntax) { $why = ConvertTo-LambekReason -Text ([string] $syntax.Message) -Language $language }
        $lines.Add(($answer.CodeUnchecked -f $why).TrimEnd(' ', ':'))
    }
    elseif ($syntax.Valid) { $lines.Add(($answer.CodeChecked -f $syntax.Tool)) }
    else { $lines.Add(($answer.CodeInvalid -f $syntax.Tool, ($syntax.Errors -join '; '))) }

    # What starting it does
    $switch = '--apply'
    if ($known.Name -eq 'PowerShell') { $switch = '-Apply' }
    $model = ConvertTo-LambekCodeModel -Plan $Plan
    $need = Get-LambekCodeNeed -Model $model
    if ($need.Changes) { $lines.Add(($answer.CodeApply -f $switch)) }
    if ($need.Delete) { $lines.Add(($answer.CodeDelete -f $switch)) }
    foreach ($note in $Code.Notes) { $lines.Add($note) }
    return $lines -join "`n"
}
