#requires -Version 7.4
<#
.SYNOPSIS
    Builds a pack (pack.json and its module) from what a PowerShell module says about its commands and from what was
    observed when they ran on a throwaway object.
.DESCRIPTION
    Nothing here is about one module: the noun of the commands gives the words and the names, their parameters say
    which commands can be said, and the observations say what a change does. A change is taken only when it has
    -WhatIf or was observed. The risk of a change comes from what was observed (a change another command undoes is
    medium, any other is high); its word is the verb of its command; the words for reading are those the low risk
    actions of two other packs already use, if they write nothing (files.create is low risk but writes). The names that are not names (notNames) are still written by hand.
.EXAMPLE
    ./tools/New-LambekPack.ps1 -Commands ScheduledTasks.json -Observed ScheduledTasks.observed.json -Name tasks -Type u -OutDirectory dsl/tasks
#>
[CmdletBinding(SupportsShouldProcess)]
[OutputType([void])]
param(
    [Parameter(Mandatory)] [string] $Commands,
    [Parameter(Mandatory)] [string] $Observed,
    [Parameter(Mandatory)] [ValidatePattern('^[a-z][a-z0-9]*$')] [string] $Name,
    # The letter of the new sort in the grammar; no other pack may use it
    [Parameter(Mandatory)] [ValidatePattern('^[a-z]$')] [string] $Type,
    [Parameter(Mandatory)] [string] $OutDirectory,
    # The packs already there: the words they use to read (show, list...) are the words to read here
    [string] $PacksDirectory = (Join-Path $PSScriptRoot '../dsl')
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$notNames = 'the|a|an|this|that|all|every|each|my|your|on|in|of|which|named|called|with|is|are|task|tasks|scheduled|ready|running|disabled|server|servers'

$list = @(Get-Content -LiteralPath $Commands -Raw | ConvertFrom-Json)
$seen = @(Get-Content -LiteralPath $Observed -Raw | ConvertFrom-Json)

# The noun of the module: the shortest noun of a Get command that also has changes
$noun = @($list | Where-Object Verb -EQ 'Get' | Sort-Object { $_.Noun.Length }, Noun |
        Where-Object { $candidate = $_.Noun; @($list | Where-Object { $_.Noun -eq $candidate -and $_.Verb -ne 'Get' }).Count -gt 0 })[0].Noun
$words = @([regex]::Matches($noun, '[A-Z][a-z0-9]*').Value | ForEach-Object { $_.ToLowerInvariant() })
$head = $words[-1]
$spoken = $words -join ' '

# What a change does, state by state: '' when the system refused
$effects = [ordered]@{}
foreach ($row in $seen) {
    $verb, $rest = $row.Command -split '-', 2
    if ($rest -ne $noun) { continue }
    if (-not $effects.Contains($verb)) { $effects[$verb] = [ordered]@{} }
    $effects[$verb][$row.Before] = $(if ($row.Error) { '' } else { $row.After })
}
$states = @($seen | ForEach-Object { $_.Before; $_.After } | Sort-Object -Unique)

# Which changes a person can say in one sentence: a command of the noun that takes only its name, and that is either
# read-only (Get), or says what it would do (-WhatIf), or was observed
$key = "${head}Name"
$taken = [ordered]@{}
$candidates = @($list | Where-Object { $_.Noun -eq $noun } | Sort-Object { $(if ($_.Verb -eq 'Get') { '' } else { $_.Verb }) })
foreach ($command in $candidates) {
    $verb = $command.Verb
    $others = @($command.Parameters | Where-Object { $_.Mandatory -and $_.Name -notin $key, 'InputObject' })
    if ($others.Count -gt 0 -or ($verb -ne 'Get' -and @($command.Parameters | Where-Object Name -EQ $key).Count -eq 0)) { continue }
    if ($verb -ne 'Get' -and -not $command.WhatIf -and -not $effects.Contains($verb)) { continue }
    $taken[$verb] = $command
}

# Risk, from what was observed: a change that another command undoes (Disable and Enable) is medium; one nothing
# undoes, or that was never observed, is high; reading is low
$risk = @{}
foreach ($verb in $taken.Keys) {
    if ($verb -eq 'Get') { $risk[$verb] = 'low'; continue }
    $moves = @(if ($effects.Contains($verb)) { foreach ($before in $effects[$verb].Keys) { $after = $effects[$verb][$before]; if ($after -and $after -ne $before) { [pscustomobject]@{ Before = $before; After = $after } } } })
    $undone = $moves.Count -gt 0 -and @($effects.Keys | Where-Object {
            $other = $_
            $other -ne $verb -and @($moves | Where-Object { $effects[$other].Contains($_.After) -and $effects[$other][$_.After] -ceq $_.Before }).Count -eq $moves.Count
        }).Count -gt 0
    $risk[$verb] = $(if ($undone) { 'medium' } else { 'high' })
}

# Words: the verb of the command; for reading, the words two other packs use to read
$read = @{}
foreach ($file in Get-ChildItem -LiteralPath $PacksDirectory -Filter pack.json -Recurse -ErrorAction SilentlyContinue) {
    $other = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
    if ($other.Name -eq $Name) { continue }
    $mine = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($action in $other.Actions) {
        if ($action.Risk -ne 'low' -or @($action['Writes']).Count -gt 0) { continue }
        foreach ($word in @($action.Verbs | Where-Object { $other.Words.ContainsKey('en') -and $other.Words['en'].ContainsKey($_) })) { [void] $mine.Add($word) }
    }
    foreach ($word in $mine) { $read[$word] = 1 + $(if ($read.ContainsKey($word)) { $read[$word] } else { 0 }) }
}
$readWords = @($read.Keys | Where-Object { $read[$_] -ge 2 } | Sort-Object)
if ($readWords.Count -eq 0) { $readWords = , 'get' }
$wordsOf = @{}
foreach ($verb in $taken.Keys) { $wordsOf[$verb] = $(if ($verb -eq 'Get') { $readWords } else { , $verb.ToLowerInvariant() }) }
$folder = "${head}Path"

# The module of the pack: the only commands its scripts may call
$code = [System.Collections.Generic.List[string]]::new()
$code.Add(@"
# Made by tools/New-LambekPack.ps1 from the module $($taken['Get'].Name -replace '^Get-', '') and from what was observed. Do not edit.
if (Get-Module -ListAvailable -Name ${noun}s) { Import-Module -Name ${noun}s }

`$script:Effects = @{
"@)
foreach ($verb in $effects.Keys) {
    $pairs = @(foreach ($state in $effects[$verb].Keys) { "'$state' = '$($effects[$verb][$state])'" }) -join '; '
    $code.Add("    '$verb' = @{ $pairs }")
}
$code.Add(@"
}

function Get-Lambek$noun {
    <#
    .SYNOPSIS
        The ${spoken}s of this system, with their state.
    .EXAMPLE
        Get-Lambek$noun -Name Backup
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string[]] `$Name)

    `$found = @(Get-$noun -ErrorAction SilentlyContinue)
    if (`$Name) { `$found = @(`$found | Where-Object { `$item = `$_; @(`$Name | Where-Object { `$item.$key -like `$_ }).Count -gt 0 }) }
    foreach (`$item in `$found | Sort-Object -Property $key, $folder) {
        [pscustomobject]@{ Name = `$item.$key; Status = "`$(`$item.State)"; Id = `$item.$folder }
    }
}

function Get-Lambek${noun}One {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string] `$Name)

    if (`$Name -match '[*?\[\]]') { throw "'`$Name' is not the name of one $spoken." }
    `$found = @(Get-Lambek$noun | Where-Object Name -EQ `$Name)
    if (`$found.Count -eq 0) { throw "There is no $spoken named `$Name on this system." }
    if (`$found.Count -gt 1) { throw "There are `$(`$found.Count) ${spoken}s named `$Name, in `$(`$found.Id -join ' and ')." }
    return `$found[0]
}
"@)
foreach ($verb in $taken.Keys) {
    if ($verb -eq 'Get') { continue }
    $native = "$verb-$noun"
    $lower = $verb.ToLowerInvariant()
    $known = $effects.Contains($verb)
    $predict = $(if ($known) {
            @"
    `$seen = `$script:Effects['$verb']
    if (-not `$seen.ContainsKey(`$item.Status)) { throw "Lambek never saw what $lower does to a $spoken that is `$(`$item.Status)." }
    `$next = `$seen[`$item.Status]
    if (-not `$next) { throw "The system refuses to $lower a $spoken that is `$(`$item.Status)." }
"@
        }
        else { "    `$next = 'Removed'" })
    $backup = $(if ($verb -eq 'Unregister' -and @($list | Where-Object Name -EQ "Export-$noun").Count) {
            @"

    # (a copy is written first: it is the only way back)
    `$base = `$(if (`$env:LOCALAPPDATA) { `$env:LOCALAPPDATA } else { Join-Path `$HOME '.local/share' })
    `$copies = Join-Path `$base 'Lambek/removed'
    `$null = New-Item -ItemType Directory -Path `$copies -Force
    Export-$noun -$key `$item.Name -$folder `$item.Id -ErrorAction Stop | Set-Content -LiteralPath (Join-Path `$copies "`$(`$item.Name)-`$(Get-Date -Format yyyyMMddHHmmssfff).xml")
"@
        }
        else { '' })
    $confirm = $(if ($taken[$verb].WhatIf) { ' -WhatIf:$false -Confirm:$false' } else { '' })
    $check = $(if ($known) {
            @"

    `$after = Get-Lambek${noun}One -Name `$Name
    for (`$i = 0; `$i -lt 25 -and `$after.Status -ne `$next; `$i++) {
        Start-Sleep -Milliseconds 200
        `$after = Get-Lambek${noun}One -Name `$Name
    }
    if (`$after.Status -ne `$next) { throw "`$Name should now be `$next but is `$(`$after.Status)." }
    return `$after
"@
        }
        else {
            @"

    return [pscustomobject]@{ Name = `$item.Name; Status = `$next; Id = `$item.Id }
"@
        })
    $code.Add(@"

function $verb-Lambek$noun {
    <#
    .SYNOPSIS
        $verb one $spoken. -WhatIf says what its state would become.
    .EXAMPLE
        $verb-Lambek$noun -Name Backup -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] `$Name)

    `$item = Get-Lambek${noun}One -Name `$Name
$predict
    if (-not `$PSCmdlet.ShouldProcess(`$item.Name, '$verb')) {
        return [pscustomobject]@{ Name = `$item.Name; Status = `$item.Status; Next = `$next; Id = `$item.Id }
    }$backup
    `$null = $native -$key `$item.Name -$folder `$item.Id -ErrorAction Stop$confirm$check
}
"@)
}
$code.Add(@"

function Select-Lambek$noun {
    <#
    .SYNOPSIS
        The ${spoken}s as they are shown: the folder (Id) only where two of them have the same name.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory, ValueFromPipeline)] [psobject] `$InputObject)

    begin { `$all = [System.Collections.Generic.List[object]]::new() }
    process { `$all.Add(`$InputObject) }
    end {
        `$twice = @(`$all | Group-Object -Property Name | Where-Object Count -GT 1).Count -gt 0
        foreach (`$item in `$all) {
            if (`$twice) { `$item } else { `$item | Select-Object -Property * -ExcludeProperty Id }
        }
    }
}
"@)
$functions = @(foreach ($verb in $taken.Keys) { "$verb-Lambek$noun" }) + "Select-Lambek$noun"
$code.Add("`nExport-ModuleMember -Function $($functions -join ', ')")

$entity = @(
    [ordered]@{ Name = $head; Priority = 58; Kind = 'text'; Pattern = "(?i)(?<=\b${head}s?\s+(?:(?:named|called)\s+)?)(?!(?:$notNames)\b)(?<v>[A-Za-z0-9][A-Za-z0-9_.-]*)(?![^\s,;!?])" }
)
$dictionary = [ordered]@{ "_${head}_" = @($Type, "$Type $Type^l", "$Type^r $Type") }
$english = [ordered]@{}
foreach ($verb in $taken.Keys) { foreach ($word in $wordsOf[$verb]) { $english[$word] = @("s $Type^l") } }
foreach ($word in $words | Select-Object -SkipLast 1) { $english[$word] = @("$Type $Type^l") }
$english[$head] = @($Type)
foreach ($state in $states) { $english[$state.ToLowerInvariant()] = @("$Type $Type^l") }

$actions = @(foreach ($verb in $taken.Keys) {
        $lower = $verb.ToLowerInvariant()
        $many = $verb -eq 'Get'
        $action = [ordered]@{
            Id       = "$Name.$(if ($many) { 'list' } else { $lower })"
            Risk     = $risk[$verb]
            Title    = [ordered]@{ en = $(if ($many) { "Show the ${spoken}s and their state" } else { "$verb a $spoken" }) }
            Verbs    = @($wordsOf[$verb])
            Examples = [ordered]@{ en = @(if ($many) { "show the ${spoken}s"; "list the disabled ${spoken}s" } else { "$lower the $spoken Backup" }) }
        }
        if ($many) {
            $map = [ordered]@{}
            foreach ($state in $states) { $map[$state.ToLowerInvariant()] = $state }
            $action.Parameters = @(
                [ordered]@{ Name = 'Name'; Entities = @($head, 'quoted') },
                [ordered]@{ Name = 'Status'; Words = $map }
            )
            $action.Template = @(
                "?Name `$items = Get-Lambek$noun -Name {{Name}}",
                "!Name `$items = Get-Lambek$noun",
                '?Status $items = $items | Where-Object Status -EQ {{Status}}',
                "`$items | Select-Lambek$noun")
            $action.Say = [ordered]@{ en = @('show the', '?Status {Status|lower}', "!Name ${spoken}s", "?Name $spoken {Name}") }
        }
        else {
            $action.Parameters = @([ordered]@{ Name = 'Name'; Entities = @($head, 'quoted'); Required = $true; Question = [ordered]@{ en = "Which ${spoken}?" } })
            $action.Template = @("`$items = $verb-Lambek$noun -Name {{Name}}", "`$items | Select-Lambek$noun")
            $action.Say = [ordered]@{ en = @("$lower the $spoken", '{Name}') }
        }
        $action.Output = 'command'
        $action.Reads = @()
        $action.Writes = @()
        $action
    })

$plural = "${spoken}s".Substring(0, 1).ToUpperInvariant() + "${spoken}s".Substring(1)
$pack = [ordered]@{
    Name        = $Name
    Version     = '0.1.0'
    Description = "$plural of this machine. Made by tools/New-LambekPack.ps1."
    Group       = 'system'
    Types       = [ordered]@{ $Type = [ordered]@{ en = "Which ${spoken}?" } }
    Entities    = $entity
    Words       = [ordered]@{ '*' = $dictionary; en = $english }
    BaseForms   = [ordered]@{ en = [ordered]@{ "${head}s" = $head } }
    Modules     = @("Lambek$noun.psm1")
    Commands    = @($functions) + 'Where-Object', 'Select-Object', 'Sort-Object'
    Category    = [ordered]@{ en = [ordered]@{ Title = $plural; Summary = "$plural of this machine."; Examples = @("show the ${spoken}s") } }
    Actions     = $actions
}

if ($PSCmdlet.ShouldProcess($OutDirectory, 'write the pack')) {
    $null = New-Item -ItemType Directory -Path $OutDirectory -Force
    Set-Content -LiteralPath (Join-Path $OutDirectory 'pack.json') -Value (($pack | ConvertTo-Json -Depth 8) -replace "`r`n", "`n") -Encoding utf8NoBOM
    Set-Content -LiteralPath (Join-Path $OutDirectory "Lambek$noun.psm1") -Value (($code -join "`n") -replace "`r`n", "`n") -Encoding utf8NoBOM
}
