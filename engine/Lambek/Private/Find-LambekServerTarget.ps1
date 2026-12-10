function Find-LambekServerTarget {
    <#
    .SYNOPSIS
        Finds the servers a request is for ("on WIN01", "on all servers", "on the linux servers") and the request
        without those words.
    .DESCRIPTION
        Nothing here is written for one language. The servers and the groups are names from the inventory, found
        whatever the case. The word "server" of the language comes from WordNet: the meaning of the English "server"
        that is a kind of computer, read in the language of the request (and the English word itself, as German and
        Italian say it). "All" is a word of logic the language learned. The words around them that only join them to
        the sentence ("on", "the", "and") are told by the treebank tagger of the language (adpositions, determiners,
        conjunctions), and go with them.
        A word for servers with no name, group or "all" near it says which server is unclear: Ask is true, and the
        request is not cut. Returns nothing when the request names no server.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        # The servers of the inventory (Read-LambekInventory)
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Servers
    )

    if ($Servers.Count -eq 0) { return $null }

    # The words of the request as they are written, each with its place: a word that is part of a path
    # (C:\Logs\WIN01, /srv/WIN01, \\WIN01\share) is never a server
    $chunks = @([regex]::Matches($Text, '\S+'))
    $cores = @(foreach ($chunk in $chunks) {
            $value = $chunk.Value
            if ($value -match '[\\/:]' -and $value -notmatch '^[\p{L}\p{N}_-]+[:]$') { '' }
            else { $value -replace '^[\p{P}\p{S}]+|[\p{P}\p{S}]+$', '' }
        })
    $count = $chunks.Count

    $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms
    if (-not $language) { $language = 'en' }
    $model = Get-LambekFormModel -Language $language
    $readings = @()
    if ($model -and $count -gt 0) { $readings = @($model.Read([string[]] @($cores | ForEach-Object { if ($_) { $_ } else { '_' } }))) }
    $tagged = $readings.Count -eq $count

    $serverWords = Get-LambekServerWord -Language $language
    $allWords = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $logic = Get-LambekLogicWord -Language $language
    if ($logic) { foreach ($entry in $logic.Kinds.GetEnumerator()) { if ($entry.Value -eq 'all') { [void] $allWords.Add($entry.Key) } } }

    $names = @{}
    foreach ($server in $Servers) { $names[$server.Name.ToUpperInvariant()] = $server }
    $groups = @{}
    foreach ($server in $Servers) { foreach ($group in $server.Groups) { $groups[$group.ToUpperInvariant()] = $true } }

    # What each word is: a server named, a group, the word for servers, "all"
    $kinds = [string[]]::new($count)
    $found = [System.Collections.Generic.List[object]]::new()
    $whole = $false
    $unclear = $false
    for ($i = 0; $i -lt $count; $i++) {
        $core = $cores[$i]
        if (-not $core) { continue }
        if ($names.ContainsKey($core.ToUpperInvariant())) { $kinds[$i] = 'name'; $found.Add($names[$core.ToUpperInvariant()]); continue }
        $plain = [LambekDictionary]::Normalize($core)
        $lemma = $(if ($tagged) { [LambekDictionary]::Normalize("$($readings[$i].Lemma)") } else { $plain })
        if ($serverWords.Contains($plain) -or $serverWords.Contains($lemma)) { $kinds[$i] = 'server' }
    }

    # Near each word for servers (three words before it, two after): the group it names, "all", or a name; without
    # any of them it is not said which server
    for ($i = 0; $i -lt $count; $i++) {
        if ($kinds[$i] -ne 'server') { continue }
        $said = $false
        $first = [Math]::Max(0, $i - 3)
        $last = [Math]::Min($count - 1, $i + 2)
        foreach ($j in $first..$last) {
            if ($j -eq $i -or -not $cores[$j]) { continue }
            if ($kinds[$j] -eq 'name') { $said = $true; continue }
            if (-not $kinds[$j] -and $groups.ContainsKey($cores[$j].ToUpperInvariant())) {
                $kinds[$j] = 'group'
                foreach ($server in $Servers | Where-Object { $_.Groups -contains $cores[$j] }) { $found.Add($server) }
                $said = $true
            }
        }
        foreach ($j in $first..$last) {
            if ($j -ne $i -and -not $kinds[$j] -and $allWords.Contains([LambekDictionary]::Normalize($cores[$j]))) {
                $kinds[$j] = 'all'
                if (-not $said) { $whole = $true }
                $said = $true
            }
        }
        if (-not $said) { $unclear = $true }
    }
    if ($whole) { foreach ($server in $Servers) { $found.Add($server) } }

    $marked = @(0..($count - 1) | Where-Object { $kinds[$_] })
    if ($count -eq 0 -or $marked.Count -eq 0) { return $null }

    # The small words that join them to the sentence go with them: before them ("on", "the", "all"), at most three, and
    # between two of them ("WIN01 and LNX01", "WIN01, LNX01")
    $joining = { param($k) $tagged -and "$($readings[$k].Upos)" -in 'ADP', 'DET' }
    foreach ($i in $marked) {
        $j = $i - 1
        $taken = 0
        while ($j -ge 0 -and -not $kinds[$j] -and $taken -lt 3 -and (& $joining $j)) { $kinds[$j] = 'joining'; $j--; $taken++ }
    }
    for ($i = 1; $i -lt $count - 1; $i++) {
        if ($kinds[$i] -or -not $kinds[$i - 1] -or -not $kinds[$i + 1]) { continue }
        if (-not $cores[$i] -or ($tagged -and "$($readings[$i].Upos)" -eq 'CCONJ')) { $kinds[$i] = 'joining' }
    }

    # (each server once, in the order of the inventory)
    $foundNames = @($found | ForEach-Object Name)
    $targets = @($Servers | Where-Object { $foundNames -contains $_.Name })
    $said = (@(0..($count - 1) | Where-Object { $kinds[$_] } | ForEach-Object { $chunks[$_].Value }) -join ' ')

    # The request without those words; a mark that ends the sentence ("?", ".") stays at its end
    $kept = [System.Text.StringBuilder]::new()
    for ($i = 0; $i -lt $count; $i++) {
        if ($kinds[$i]) {
            $end = [regex]::Match($chunks[$i].Value, '[.!?\uFF1F]+$').Value
            if ($end -and $i -eq $count - 1 -and $kept.Length -gt 0) { [void] $kept.Append($end) }
            continue
        }
        if ($kept.Length -gt 0) { [void] $kept.Append(' ') }
        [void] $kept.Append($chunks[$i].Value)
    }

    return [pscustomobject]@{
        Servers  = $targets
        All      = $whole
        Ask      = $unclear -and $targets.Count -eq 0
        Said     = $said
        Rest     = $kept.ToString()
        Language = $language
    }
}

function Get-LambekServerWord {
    # The words a language has for a server: the meaning of the English "server" that is a kind of computer (WordNet
    # 04224016-n, found by its place under "computer", never by its number), read in the language, with the English
    # words of that meaning, which several languages say as they are ("der Server", "il server")
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    if ($null -eq $script:ServerWords) { $script:ServerWords = @{} }
    if ($script:ServerWords.ContainsKey($Language)) { return , $script:ServerWords[$Language] }

    $words = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $english = Get-LambekDictionary -Language en
    $meanings = @(foreach ($synset in $english.Senses('server', 'en', 'n')) {
            if (Test-LambekKindOf -Dictionary $english -Synset $synset -Word 'computer') { $synset }
        })
    $own = $(if ($Language -eq 'en') { $english } else { Get-LambekDictionary -Language $Language })
    foreach ($synset in $meanings) {
        foreach ($word in @($english.Written($synset, 'en')) + @($own.Written($synset, $Language))) {
            # (a single word: "ordenador principal" is not said for a server)
            if ($word -and $word -notmatch '[_\s]') { [void] $words.Add([LambekDictionary]::Normalize($word)) }
        }
    }
    $script:ServerWords[$Language] = $words
    return , $words
}

function Test-LambekKindOf {
    # True when a meaning is, a few steps up its hypernyms, a meaning the English word names
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [object] $Dictionary,

        [Parameter(Mandatory)]
        [string] $Synset,

        [Parameter(Mandatory)]
        [string] $Word
    )

    $level = @($Synset)
    for ($step = 0; $step -lt 6 -and $level.Count -gt 0; $step++) {
        $next = @(foreach ($item in $level) {
                foreach ($link in $Dictionary.Links($item)) { if ($link -like 'hyper:*') { $link.Substring(6) } }
            })
        foreach ($item in $next) { if (@($Dictionary.Written($item, 'en')) -contains $Word) { return $true } }
        $level = $next
    }
    return $false
}
