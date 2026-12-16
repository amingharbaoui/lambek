function Get-LambekCountClash {
    [CmdletBinding()]
    param(
        # The things just told: the clash is said only when one of them is in it
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Told,

        [Parameter(Mandatory)]
        [string] $Language,

        [string] $Register = 'vous'
    )

    # "j'ai 2 chats" and "Minou, Tom et Felix sont mes chats": the number of a thing the user said he has, against the
    # ones he named as his, of the same thing. More named than he has cannot all be true: it is said, with the sentences,
    # and both are kept, as with a thing told and its opposite. The verb that says one has is the one of the language
    # (Dialogue.Problems.Have, learned where English says "have"); what is his, a thing said with a word its treebanks tag
    # as saying whose, for the one who speaks (Poss=Yes, Person=1 or Person[psor]=1: "mes", "my", "meine"), or learned so
    # (Dialogue.General.Mine: "mio"). Nothing is said where either
    # cannot be read
    if (@($Told).Count -eq 0) { return $null }
    $lexicon = Get-LambekLexicon -Language $Language
    $general = $lexicon.Dialogue['General']
    $problems = $lexicon.Dialogue['Problems']
    $have = $(if ($problems -and $problems['Have']) { ConvertTo-LambekNormalizedText -Text "$($problems['Have'])" } else { '' })
    $model = Get-LambekFormModel -Language $Language
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    if (-not $have -or -not $model -or -not $general -or -not $data['Clash']) { return $null }
    $logic = Get-LambekLogicWord -Language $Language
    $copulas = @(@($logic.Copulas) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
    $dictionary = Get-LambekDictionary -Language $Language
    $lemmaOf = { param([string] $word) Get-LambekNounLemmaSet -Word $word -Language $Language -Dictionary $dictionary -Model $model }
    # (a word that says the one who speaks has it: "mes", "my", "meine"; learned where English says "my" too
    # (Dialogue.General.Mine), where the treebanks do not tag its person, "mio")
    $mineWords = @(@($general['Mine']) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
    $mine = {
        param([string] $word)
        if ((ConvertTo-LambekNormalizedText -Text $word) -in $mineWords) { return $true }
        $tags = $null
        if (-not $model.Tags.TryGetValue($word.ToLowerInvariant(), [ref] $tags)) { return $false }
        return @($tags | Where-Object { "|$_|" -match '\|Poss=Yes\|' -and "|$_|" -match '\|Person(?:\[psor\])?=1\|' }).Count -gt 0
    }
    $roles = { param($fact) if ($fact.PSObject.Properties['Values'] -and $fact.Values) { $fact.Values } elseif ($fact.PSObject.Properties['Parameters'] -and $fact.Parameters) { $fact.Parameters } else { @{} } }
    $here = @((Get-LambekTold).ToArray())
    $hashes = @($here | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    $all = @(@((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $hashes }) + $here + @($Told | Where-Object { $here -notcontains $_ }))
    # The numbers told of what he has, the last for each thing; the ones named as his, each thing
    $counts = [ordered]@{}
    $named = [System.Collections.Generic.List[object]]::new()
    foreach ($fact in $all) {
        if (-not $fact -or ($fact.PSObject.Properties['Condition'] -and $fact.Condition) -or ($fact.PSObject.Properties['Negated'] -and $fact.Negated)) { continue }
        if ($fact.PSObject.Properties['Replaced'] -and $fact.Replaced) { continue }
        $action = ConvertTo-LambekNormalizedText -Text "$($fact.Action)"
        if ($action -eq "verb:$have" -and $fact.Agent -eq 'speaker') {
            foreach ($value in @((& $roles $fact).Values)) {
                $match = [regex]::Match("$([LambekNumberWords]::Digitize((Format-LambekValue -Value $value), $Language))", '^(\d+)\s+(\p{L}+)$')
                if (-not $match.Success) { continue }
                # (one thing for all its forms: "chats" and "chat" are kept under the first of their lemmas)
                $set = & $lemmaOf $match.Groups[2].Value
                $key = @([string[]] [System.Linq.Enumerable]::ToArray($set) | Sort-Object)[0]
                $counts[$key] = [pscustomobject]@{ Number = [int] $match.Groups[1].Value; Lemmas = $set; Fact = $fact }
                break
            }
            continue
        }
        # ("Minou est mon chat": told as one being of a kind, or read as one being something)
        $name = $null
        $words = @()
        if ($action -eq 'verb:category' -and "$($fact.Core)" -match '^category\(is\|name:([^|]+)\|op:') {
            $name = $Matches[1]
            $words = @([regex]::Matches("$($fact.Text)", '\p{L}+') | ForEach-Object { $_.Value } | Select-Object -Skip 1)
        }
        elseif ($action -in @($copulas | ForEach-Object { "verb:$_" }) -and $fact.Agent -eq 'other' -and $fact.Name) {
            $name = ConvertTo-LambekNormalizedText -Text "$($fact.Name)"
            $words = @(foreach ($value in @((& $roles $fact).Values)) { [regex]::Matches((Format-LambekValue -Value $value), '\p{L}+') | ForEach-Object { $_.Value } })
        }
        if (-not $name -or $words.Count -lt 2) { continue }
        $owner = @($words | Where-Object { & $mine $_ })
        if ($owner.Count -ne 1) { continue }
        $named.Add([pscustomobject]@{ Name = $name; Lemmas = (& $lemmaOf $words[-1]); Fact = $fact })
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($key in @($counts.Keys)) {
        $count = $counts[$key]
        $these = @($named | Where-Object { $_.Lemmas.Overlaps($count.Lemmas) })
        $names = @($these | ForEach-Object { $_.Name } | Select-Object -Unique)
        if ($names.Count -le $count.Number) { continue }
        # (only when one of the things just told is in it)
        $in = @(@($count.Fact) + @($these | ForEach-Object { $_.Fact }))
        if (@($Told | Where-Object { $in -contains $_ }).Count -eq 0) { continue }
        $lines.Add($data['Clash'])
        $shown = @{}
        foreach ($fact in $in) {
            $line = "- $(Format-LambekFact -Fact $fact -Language $Language -Register $Register)"
            if ($shown.ContainsKey($line)) { continue }
            $shown[$line] = $true
            $lines.Add($line)
        }
    }
    if ($lines.Count -eq 0) { return $null }
    return ($lines -join "`n")
}
