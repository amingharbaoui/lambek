#requires -Version 7.4
<#
.SYNOPSIS
    Builds a pack (pack.json and its module) from what a PowerShell module says about its commands and from what was
    observed when they ran on a throwaway object.
.DESCRIPTION
    Nothing here is about one module: the noun of the commands gives the words and the names, their parameters say
    which commands can be said, and the observations say what a change does. A change is taken only when it has
    -WhatIf or was observed. The English verbs below are the only words written by hand.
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
    [Parameter(Mandatory)] [string] $OutDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$verbs = [ordered]@{
    Get        = @{ Risk = 'low'; Words = 'show', 'list', 'display' }
    Enable     = @{ Risk = 'medium'; Words = , 'enable' }
    Disable    = @{ Risk = 'medium'; Words = , 'disable' }
    Start      = @{ Risk = 'medium'; Words = , 'start' }
    Stop       = @{ Risk = 'medium'; Words = , 'stop' }
    Unregister = @{ Risk = 'high'; Words = 'unregister', 'remove', 'delete' }
}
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

$taken = [ordered]@{}
foreach ($verb in $verbs.Keys) {
    $command = @($list | Where-Object { $_.Verb -eq $verb -and $_.Noun -eq $noun })
    if ($command.Count -eq 0) { continue }
    if ($verb -ne 'Get' -and -not $command[0].WhatIf -and -not $effects.Contains($verb)) { continue }
    $taken[$verb] = $command[0]
}
$key = "${head}Name"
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
$functions = @(foreach ($verb in $taken.Keys) { "$verb-Lambek$noun" })
$code.Add("`nExport-ModuleMember -Function $($functions -join ', ')")

$entity = @(
    [ordered]@{ Name = $head; Priority = 58; Kind = 'text'; Pattern = "(?i)(?<=\b${head}s?\s+(?:(?:named|called)\s+)?)(?!(?:$notNames)\b)(?<v>[A-Za-z0-9][A-Za-z0-9_.-]*)(?![^\s,;!?])" }
)
$dictionary = [ordered]@{ "_${head}_" = @($Type, "$Type $Type^l", "$Type^r $Type") }
$english = [ordered]@{}
foreach ($verb in $taken.Keys) { foreach ($word in $verbs[$verb].Words) { $english[$word] = @("s $Type^l") } }
foreach ($word in $words | Select-Object -SkipLast 1) { $english[$word] = @("$Type $Type^l") }
$english[$head] = @($Type)
foreach ($state in $states) { $english[$state.ToLowerInvariant()] = @("$Type $Type^l") }

$actions = @(foreach ($verb in $taken.Keys) {
        $lower = $verb.ToLowerInvariant()
        $many = $verb -eq 'Get'
        $action = [ordered]@{
            Id       = "$Name.$(if ($many) { 'list' } else { $lower })"
            Risk     = $verbs[$verb].Risk
            Title    = [ordered]@{ en = $(if ($many) { "Show the ${spoken}s and their state" } else { "$verb a $spoken" }) }
            Verbs    = @($verbs[$verb].Words)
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
                '$items | Select-Object Name, Status, Id')
            $action.Say = [ordered]@{ en = @('show the', '?Status {Status|lower}', "!Name ${spoken}s", "?Name $spoken {Name}") }
        }
        else {
            $action.Parameters = @([ordered]@{ Name = 'Name'; Entities = @($head, 'quoted'); Required = $true; Question = [ordered]@{ en = "Which ${spoken}?" } })
            $action.Template = @("`$items = $verb-Lambek$noun -Name {{Name}}", '$items | Select-Object Name, Status, Next, Id')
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
