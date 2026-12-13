function Get-LambekItemSummary {
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]] $Items
    )

    # What a step worked on, in numbers: files and folders, their size, the largest and the newest
    $files = 0
    $folders = 0
    $bytes = 0L
    $largest = $null
    $newest = $null
    $extensions = [System.Collections.Generic.SortedDictionary[string, int]]::new([System.StringComparer]::Ordinal)
    foreach ($item in @($Items | Where-Object { $null -ne $_ })) {
        $isFolder = $item -is [System.IO.DirectoryInfo] -or ($item.PSObject.Properties['PSIsContainer'] -and $item.PSIsContainer)
        if ($isFolder) { $folders++; continue }
        $files++
        $length = 0L
        if ($item.PSObject.Properties['Length'] -and $item.Length -is [long]) { $length = $item.Length }
        $bytes += $length
        $name = [string] $item
        if ($item.PSObject.Properties['Name']) { $name = [string] $item.Name }
        # Ties go to the smaller name, so the same files always give the same sentence
        if (-not $largest -or $length -gt $largest.Bytes -or ($length -eq $largest.Bytes -and [string]::CompareOrdinal($name, $largest.Name) -lt 0)) {
            $largest = [pscustomobject]@{ Name = $name; Bytes = $length }
        }
        if ($item.PSObject.Properties['LastWriteTime']) {
            $when = [datetime] $item.LastWriteTime
            if (-not $newest -or $when -gt $newest.When -or ($when -eq $newest.When -and [string]::CompareOrdinal($name, $newest.Name) -lt 0)) {
                $newest = [pscustomobject]@{ Name = $name; When = $when }
            }
        }
        $extension = [System.IO.Path]::GetExtension($name).ToLowerInvariant()
        if ($extension) { $extensions[$extension] = 1 + $(if ($extensions.ContainsKey($extension)) { $extensions[$extension] } else { 0 }) }
    }

    [pscustomobject]@{
        Files      = $files
        Folders    = $folders
        Bytes      = $bytes
        Largest    = $largest
        Newest     = $newest
        Extensions = $extensions
    }
}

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
        $more.Add(($report.Newest -f $Summary.Newest.Name, $Summary.Newest.When.ToString($answer.Files.DateFormat, $culture)))
    }
    return $more -join ' '
}

function Format-LambekItemCount {
    # "3 files", "1 folder", or "4 items" for both
    param([pscustomobject] $Summary, [object] $Report, [string] $Language)

    $noun = 'item'
    if ($Summary.Folders -eq 0) { $noun = 'file' }
    elseif ($Summary.Files -eq 0) { $noun = 'folder' }
    return Format-LambekPlural -Template $Report.Nouns[$noun] -Language $Language -Values @($Summary.Files + $Summary.Folders)
}

function Get-LambekStepVerb {
    # The verb of the action of a step, as its pack says it ("supprimer", "delete"); nothing in a language its pack
    # has no words for
    param([pscustomobject] $Step, [string] $Language)

    $found = Get-LambekAction -Id $Step.Action
    $types = @(foreach ($word in $found.Action.Verbs) {
            if ($found.Pack.Words.ContainsKey($Language) -and $found.Pack.Words[$Language].ContainsKey($word)) { @($found.Pack.Words[$Language][$word]) -match '^s\b' }
        })
    return Get-LambekActionVerb -Action $found.Action -Language $Language -Types $types
}

function Get-LambekConfirmLabel {
    # What a yes would do, said on the link that gives it: the verb of the action and what it counts ("Supprimer 3
    # fichiers", "Move 2 files"), and the verb alone for the button of a code. Nothing when more than one step would
    # change something, or when the action has no verb in this language: the app then says it in its own words
    param([pscustomobject] $Plan, [pscustomobject] $Simulation, [string] $Language)

    $changing = @($Simulation.Steps | Where-Object { $_.Count -gt 0 -and $_.Risk -ne 'low' })
    if ($changing.Count -ne 1) { return $null }
    # (files are counted; a service or a process is named, when there are few: "Redemarrer nginx")
    $named = @($changing[0].Affected | Where-Object { $_ })
    if (-not $changing[0].Summary -and ($named.Count -eq 0 -or $named.Count -gt 3)) { return $null }
    $step = $Plan.Steps[$changing[0].Step - 1]
    if (-not $step.Action) { return $null }
    # (in the language of the window when it is given, else in the language the step was asked in)
    if (-not $Language) { $Language = $step.Language }
    if (-not $Language) { return $null }
    try { $report = (Get-LambekLexicon -Language $Language).Answer.Report }
    catch { return $null }
    if (-not $report) { return $null }
    $verb = Get-LambekStepVerb -Step $step -Language $Language
    if (-not $verb) { return $null }
    $culture = [cultureinfo]::GetCultureInfo($Language)
    $verb = $verb.Substring(0, 1).ToUpper($culture) + $verb.Substring(1)
    if (-not $changing[0].Summary) {
        # (on servers, what a step affects is said "WIN01: nginx": the name is enough here, the rows say where)
        $names = @($named | ForEach-Object { ($_ -replace '^[A-Za-z0-9-]+: ', '') } | Select-Object -Unique)
        return [pscustomobject]@{ Label = "$verb $($names -join ', ')"; Verb = $verb }
    }
    return [pscustomobject]@{ Label = "$verb $(Format-LambekItemCount -Summary $changing[0].Summary -Report $report -Language $Language)"; Verb = $verb }
}
