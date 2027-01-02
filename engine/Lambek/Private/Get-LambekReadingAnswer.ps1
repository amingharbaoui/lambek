function Get-LambekReadingAnswer {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        # What the run gave for this step
        [Parameter(Mandatory)]
        [pscustomobject] $Result,

        [Parameter(Mandatory)]
        [string] $Language
    )

    # What a reading found, said before its rows: the one asked for first ("the largest is ..."), then how many there are.
    # Every value is one of the rows or a count of the run; what was not measured is not said
    $answer = (Get-LambekLexicon -Language $Language).Answer
    $report = $answer.Report
    $rows = @(foreach ($row in $Result.Output) { if ($null -ne $row -and $row -isnot [string]) { $row } })
    if ($rows.Count -eq 0) { return '' }
    $said = [System.Collections.Generic.List[string]]::new()
    # (the rows of a run on servers all say where they come from, those of this computer never do)
    $servers = @(if ($rows[0].PSObject.Properties['Server']) { $rows | ForEach-Object { if ($_.PSObject.Properties['Server']) { $_.Server } } | Where-Object { $_ } | Select-Object -Unique })

    if (-not ($Result.PSObject.Properties['Summary'] -and $Result.Summary)) {
        # Services, processes, disks, the audit log: "Here you go: the stopped services.", from the sentence of the plan
        $action = (Get-LambekAction -Id $Step.Action).Action
        if (-not $report['Here'] -or -not $action.ContainsKey('Say') -or -not $action.Say.ContainsKey($Language)) { return '' }
        $sentence = Get-LambekStepSentence -Step $Step -Language $Language -Units $answer.Units -Unchecked
        $what = $sentence -replace '^\S+\s+', ''
        # (a sentence that names no more than a path has nothing to say here)
        if (-not $what -or $what -eq "$($Step.Parameters['Path'])") { return '' }
        return $report.Here -f $what
    }

    # The first one of an order: looked up in the rows, whatever the order they came in (several servers give several lists)
    $order = $Step.Parameters['Order']
    $first = $null
    if ($order -and $report['First'] -and $report.First[$order]) {
        $field = $(if ($order -in 'largest', 'smallest') { 'Length' } else { 'LastWriteTime' })
        $known = @(foreach ($row in $rows) { if ($row.PSObject.Properties[$field] -and $null -ne $row.$field -and $row.PSObject.Properties['FullName']) { $row } })
        $best = $null
        foreach ($row in $known) {
            $value = $(if ($field -eq 'Length') { [long] $row.Length } else { [datetime] $row.LastWriteTime })
            # (of two equal ones, the first of the rows)
            if ($null -eq $best -or $(if ($order -in 'largest', 'newest') { $value -gt $best } else { $value -lt $best })) {
                $best = $value
                $first = $row
            }
        }
    }
    if ($first) {
        $full = [string] $first.FullName
        $cut = [Math]::Max($full.LastIndexOf('/'), $full.LastIndexOf('\'))
        $folder = $(if ($cut -gt 0) { $full.Substring(0, $cut) } else { $full })
        $measure = $(if ($field -eq 'Length') { Format-LambekHumanValue -Name 'Size' -Value ([long] $first.Length) -Units $answer.Units }
            else { Format-LambekDay -Day ([datetime] $first.LastWriteTime) -Language $Language -Pattern $answer.Files.DateFormat -Culture ([cultureinfo]::GetCultureInfo($answer.Files.Culture)) })
        $place = $folder
        if ($first.PSObject.Properties['Server'] -and $first.Server) { $place += " ($($first.Server))" }
        $said.Add(($report.First[$order] -f $full.Substring($cut + 1), $measure, $place))
        # (the same size to the byte: neither is larger; known only when every row is there)
        if ($field -eq 'Length' -and -not $Step.Parameters.Contains('Count')) {
            $same = -1
            foreach ($row in $known) { if ([long] $row.Length -eq $best) { $same++ } }
            if ($same -gt 0) { $said.Add((Format-LambekPlural -Template $report.Same -Language $Language -Values @($same))) }
        }
        # (a number asked for: the rows are those, nothing was counted)
        if ($Step.Parameters.Contains('Count')) { return $said -join ' ' }
    }

    $things = Format-LambekItemCount -Summary $Result.Summary -Report $report -Language $Language
    if ($servers.Count -gt 0) { $things += " $($answer.OnTarget -f (Join-LambekServerName -Names $servers -And $answer.And))" }
    elseif ($Step.Parameters.Contains('Path') -and $Step.Parameters['Path'] -is [string]) { $things += $report.In -f $Step.Parameters['Path'] }
    $size = ''
    if ($Result.Summary.Bytes -gt 0) { $size = $report.Total -f (Format-LambekHumanValue -Name 'Size' -Value $Result.Summary.Bytes -Units $answer.Units) }
    $said.Add(($report.Read -f $things, $size))
    return $said -join ' '
}
