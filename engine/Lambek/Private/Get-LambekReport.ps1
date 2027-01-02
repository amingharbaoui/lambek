function Get-LambekReport {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        [Parameter(Mandatory)]
        [pscustomobject] $Summary,

        [Parameter(Mandatory)]
        [string] $Language,

        # Only what was done, without the largest and the newest
        [switch] $Short
    )

    # Data to text: the facts of the run, said with the verb of the action. Nothing is said that the run did not give
    $answer = (Get-LambekLexicon -Language $Language).Answer
    $report = $answer.Report
    $count = $Summary.Files + $Summary.Folders
    if ($count -eq 0) { return $report.None }

    $things = Format-LambekItemCount -Summary $Summary -Report $report -Language $Language
    # (and on which servers, when it was there)
    if ($Summary.PSObject.Properties['Servers'] -and @($Summary.Servers).Count -gt 0) { $things += " $($answer.OnTarget -f (Join-LambekServerName -Names @($Summary.Servers) -And $answer.And))" }
    $size = $null
    if ($Summary.Bytes -gt 0) { $size = Format-LambekHumanValue -Name 'Size' -Value $Summary.Bytes -Units $answer.Units }

    # A read finds; a change says its verb in the past ("deleted", "copied")
    if (-not @($Step.Writes).Count -and $Step.Risk -eq 'low') {
        $sentence = $report.Read -f $things, $(if ($size) { $report.Total -f $size } else { '' })
    }
    else {
        $verb = Get-LambekStepVerb -Step $Step -Language $Language
        $done = $null
        $dictionary = Get-LambekDictionary -Language $Language
        # (French and English from their dictionaries; the other languages as their treebanks say the past participle)
        if ($verb -and $Language -notin 'fr', 'en') {
            # (its lemma, then the participle that agrees with nothing, as seen or as the verbs like it make it; else
            # a participle seen with this very verb: nothing said rather than a form made up)
            $model = Get-LambekFormModel -Language $Language
            if ($model) {
                $lemma = $model.Written($model.LemmaFor($verb, 'VERB'))
                $how = ''
                $made = @($model.Inflect($lemma, 'VERB', 'Gender=Masc|Number=Sing|Tense=Past|VerbForm=Part', [ref] $how) | Where-Object { $_ })
                if ($made.Count -gt 0 -and $how -in 'seen', 'like') { $done = $made[0] }
                else {
                    $made = @($model.Inflect($lemma, 'VERB', 'VerbForm=Part', [ref] $how) | Where-Object { $_ })
                    if ($made.Count -gt 0 -and $how -eq 'seen') { $done = $made[0] }
                }
            }
        }
        elseif ($verb -and $dictionary) { $done = $dictionary.Participle($verb, $Language) }
        if (-not $done) { return (Format-LambekPlural -Template $answer.Done -Language $Language -Values @($count)) }
        $sentence = $report.Did -f $done, $things, $(if ($size) { $report.Size -f $size } else { '' })
        if ($Step.Parameters.Contains('Destination')) { $sentence = $sentence.TrimEnd('.') + ($report.To -f $Step.Parameters['Destination']) + '.' }
    }
    if ($Short -or $count -lt 2) { return $sentence }

    # Quantity: the largest file when there is more than one, the newest when it is another one
    $more = [System.Collections.Generic.List[string]]::new()
    $more.Add($sentence)
    if ($Summary.Largest -and $Summary.Largest.Bytes -gt 0) {
        $more.Add(($report.Largest -f $Summary.Largest.Name, (Format-LambekHumanValue -Name 'Size' -Value $Summary.Largest.Bytes -Units $answer.Units)))
    }
    if ($Summary.Newest -and (-not $Summary.Largest -or $Summary.Newest.Name -ne $Summary.Largest.Name)) {
        $culture = [cultureinfo]::GetCultureInfo($answer.Files.Culture)
        $more.Add(($report.Newest -f $Summary.Newest.Name, (Format-LambekDay -Day $Summary.Newest.When -Language $Language -Pattern $answer.Files.DateFormat -Culture $culture)))
    }
    return $more -join ' '
}
