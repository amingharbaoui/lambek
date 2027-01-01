function Get-LambekMemoryPage {
    # What Lambek keeps about the user, for the page of the settings: what was told, the newest first (what a later thing
    # told took back is not shown), the words taught, and how many requests are remembered
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param()

    $facts = @((Get-LambekToldJournal).ToArray() | Where-Object { -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) } |
            ForEach-Object { [ordered]@{ id = "$($_.Hash)"; text = "$($_.Text)"; told = "$($_.Told)" } })
    [array]::Reverse($facts)
    $learned = Get-LambekLearnedWord
    $words = @(foreach ($language in @($learned.Keys | Sort-Object)) {
            foreach ($word in @($learned[$language].Keys | Sort-Object)) {
                # (a word taught as a kind of value, "_path_", means no other word)
                $means = $learned[$language][$word]
                [ordered]@{ language = $language; word = $word; means = $(if ($means -match '^_') { $null } else { $means }) }
            }
        })
    return [ordered]@{ facts = $facts; words = $words; requests = @((Get-LambekMemoryStore).Items | Where-Object { $_ }).Count }
}

function Add-LambekMemoryNote {
    # Something the user writes in the settings for Lambek to know, read as if it were told in a chat and kept the same
    # way. Returns whether it was kept: a question, an order or a sentence Lambek cannot read is not, and nothing runs
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    $told = $script:Told
    $hidden = $script:Incognito
    try {
        $script:Told = [System.Collections.Generic.List[object]]::new()
        $script:Incognito = $false
        $script:NoteWritten = $true
        $before = @((Get-LambekToldJournal).ToArray() | ForEach-Object Text)
        $plan = New-LambekPlan -Text $Text
        if (@($plan.Steps | Where-Object { $_.PSObject.Properties['Statement'] -and $_.Statement }).Count -gt 0) { Add-LambekTold -Plan $plan }
        return @((Get-LambekToldJournal).ToArray()).Count -gt $before.Count
    }
    finally {
        $script:Told = $told
        $script:Incognito = $hidden
        $script:NoteWritten = $false
    }
}

function Remove-LambekLearnedWord {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it on the page of the memory.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Word,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $learned = Get-LambekLearnedWord
    if (-not $learned.ContainsKey($Language) -or -not $learned[$Language].ContainsKey($Word)) { return }
    $learned[$Language].Remove($Word)
    Save-LambekLearnedWord
    $script:LexiconCache.Clear()
    $script:ActionIndexCache.Clear()
    Clear-LambekReadCache
}
