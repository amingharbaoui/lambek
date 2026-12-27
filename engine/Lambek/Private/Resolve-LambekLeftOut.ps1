function Resolve-LambekLeftOut {
    # "Les pdf" said to "que faut-il laisser de cote ?": what the reply names is left out of the action, never what it is
    # done to. Only a reply that names things and nothing else: "seulement les pdf", "tout sauf les pdf" say something
    # else, and the question stays. Nothing when the reply does not answer it
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [string] $Text
    )

    $step = @($Plan.Steps | Where-Object { $_.Action -and @($_.Questions) -contains (Get-LambekLexicon -Language $_.Language).ExclusionQuestion }) | Select-Object -First 1
    if (-not $step) { return }
    $language = $step.Language
    $exceptions = @(Get-LambekExceptionParameter -ActionId $step.Action -Language $language)
    if ($exceptions.Count -eq 0) { return }
    $lexicon = Get-LambekLexicon -Language $language
    $typed = (Get-LambekGrammarLexicon -Language $language).Words
    $model = Get-LambekFormModel -Language $language

    $reply = ConvertTo-LambekRequest -Text $Text -Language $language
    for ($i = 0; $i -lt @($reply.Tokens).Count; $i++) {
        $token = "$(@($reply.Tokens)[$i])"
        $word = "$(@($reply.Words)[$i])"
        if ($token -match '^_\w+_$') { continue }
        if ($word -in $lexicon.Negations -or $word -in $lexicon.Exclusions -or (Test-LambekActionVerb -Word $word)) { return }
        if ($typed.ContainsKey($word) -and @($typed[$word] | Where-Object { $_ -match '(^|\s)[oa](\s|$)' }).Count -gt 0) { continue }
        if ($model -and @($model.Tags[$token] | Where-Object { $_ -match '^DET\|.*PronType=Art' -or $_ -like 'CCONJ|*' }).Count -gt 0) { continue }
        return
    }

    # Read as it would be after the word that leaves out
    $action = (Get-LambekAction -Id $step.Action).Action
    $word = @($lexicon.Exclusions | Where-Object { $leave = $_; @($exceptions | Where-Object { $leave -in $_.After }).Count -gt 0 })[0]
    $read = ConvertTo-LambekRequest -Text "$word $Text" -Language $language
    $filled = Get-LambekParameter -Action $action -Request $read -Grammar (Resolve-LambekGrammar -Request $read)
    $names = @($filled.Values.Keys)
    if ($names.Count -eq 0 -or @($names | Where-Object { $_ -notin @($exceptions | ForEach-Object { $_.Name }) }).Count -gt 0) { return }
    $edited = $Plan
    foreach ($name in $names) { $edited = Set-LambekPlanParameter -Plan $edited -Step $step.Step -Name $name -Value (Format-LambekValue -Value $filled.Values[$name]) }
    return $edited
}
