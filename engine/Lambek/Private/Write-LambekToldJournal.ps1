function Write-LambekToldJournal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Fact
    )

    # One line per thing told, never changed afterwards: each line carries the hash of the line before,
    # so a line added, removed or edited by hand is seen when the journal is read. Nothing is written in an incognito chat,
    # nor when the user turned the memory off
    $now = Get-LambekNow
    $Fact.Told = $now.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    if (-not (Test-LambekKept -What 'Told')) { return }
    $folder = Split-Path -Path $script:ToldPath -Parent
    if ($folder -and -not (Test-Path -LiteralPath $folder)) { New-Item -Path $folder -ItemType Directory -Force | Out-Null }
    # The line follows the last one that can be trusted
    $journal = Get-LambekToldJournal
    $previousHash = ''
    if ($journal.Count -gt 0) { $previousHash = $journal[$journal.Count - 1].Hash }
    $lexicon = Get-LambekLexicon -Language $Fact.Language
    $values = [ordered]@{}
    foreach ($name in $Fact.Parameters.Keys) { $values[$name] = Format-LambekValue -Value $Fact.Parameters[$name] }
    $entry = [ordered]@{
        Told         = $Fact.Told
        Text         = $Fact.Text
        Said         = $(if ($Fact.PSObject.Properties['Said']) { $Fact.Said } else { $null })
        Negated      = $(if ($Fact.PSObject.Properties['Negated']) { [bool] $Fact.Negated } else { $false })
        Core         = $(if ($Fact.PSObject.Properties['Core']) { $Fact.Core } else { $Fact.Form })
        ReasonFor    = $(if ($Fact.PSObject.Properties['ReasonFor']) { $Fact.ReasonFor } else { $null })
        Language     = $Fact.Language
        Form         = $Fact.Form
        Action       = $Fact.Action
        Values       = $values
        What         = $(if ($Fact.PSObject.Properties['What'] -and $Fact.What) { $Fact.What } else { Get-LambekStepSentence -Step ([pscustomobject]@{ Action = $Fact.Action; Parameters = $Fact.Parameters; Output = $null }) -Language $Fact.Language -Units $lexicon.Answer.Units -Unchecked })
        Agent        = $Fact.Agent
        Name         = $Fact.Name
        Wish         = $Fact.Wish
        Time         = $Fact.Time
        Day          = $Fact.Day
        Status       = 'told'
        Source       = 'user'
        PreviousHash = $previousHash
    }
    # Naskh: a thing told that cannot be true with an older one replaces it. The journal is never changed, so the new
    # line names the hash of the line it replaces, and the old line stays where it was, with the day it was told
    if ($Fact.PSObject.Properties['Replaces'] -and $Fact.Replaces) {
        $entry.Status = 'replaces'
        $entry.Replaces = "$($Fact.Replaces)"
    }
    # A rule: its condition is kept with it, in the same shape as a thing told
    if ($Fact.PSObject.Properties['Condition'] -and $Fact.Condition) {
        $if = $Fact.Condition
        $ifValues = [ordered]@{}
        if ($if.PSObject.Properties['Values']) { foreach ($name in @($if.Values.Keys)) { $ifValues[$name] = "$($if.Values[$name])" } }
        else { foreach ($name in @($if.Parameters.Keys)) { $ifValues[$name] = Format-LambekValue -Value $if.Parameters[$name] } }
        $entry.Condition = [ordered]@{
            Text     = $if.Text
            Said     = $(if ($if.PSObject.Properties['Said']) { $if.Said } else { $null })
            Negated  = [bool] ($if.PSObject.Properties['Negated'] -and $if.Negated)
            Core     = $(if ($if.PSObject.Properties['Core']) { $if.Core } else { $null })
            Language = $if.Language
            Form     = $if.Form
            Action   = $if.Action
            Values   = $ifValues
            Agent    = $if.Agent
            Name     = $if.Name
            Time     = $if.Time
            Day      = $if.Day
        }
        $entry.Then = $Fact.Then
        $entry.ThenForm = $Fact.ThenForm
    }
    # One of several told in one sentence ("Minou, Tom et Felix sont mes chats"): that sentence, to be said back whole
    if ($Fact.PSObject.Properties['Joined'] -and $Fact.Joined) { $entry.Joined = "$($Fact.Joined)" }
    $entry.Hash = Get-LambekHash -Text ($entry | ConvertTo-Json -Compress -Depth 4)
    $Fact.Hash = $entry.Hash
    Add-Content -LiteralPath $script:ToldPath -Value ($entry | ConvertTo-Json -Compress -Depth 4) -Encoding utf8
    $line = [pscustomobject] $entry
    if ($entry.Contains('Condition')) { $line.Condition = [pscustomobject] $entry.Condition }
    $journal.Add($line)
    [void] (Add-LambekBoardFact -Fact $line -Status 'told' -Source 'journal')
}
