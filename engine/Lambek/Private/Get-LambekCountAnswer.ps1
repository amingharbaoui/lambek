function Get-LambekCountAnswer {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Asked,

        # Everything held, the oldest first: things told and things deduced
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Facts,

        [Parameter(Mandatory)]
        [string] $Language,

        [string] $Register = 'vous',

        # Only the first line of the answer, and nothing kept: for a number worked out again (Get-LambekDerivationVerdict)
        [switch] $Check
    )

    # The numbers told with the thing counted ("j'ai 3 chats", "ma soeur a deux chats"), the last one told for each one,
    # put together as the question says: added up, compared, or said as it is. Every number used is said with the
    # sentence it was told in, and the calculation is written out: the answer can be checked by hand
    $lexicon = Get-LambekLexicon -Language $Language
    $say = $lexicon.Dialogue.Say
    $general = $lexicon.Dialogue['General']
    $dictionary = Get-LambekDictionary -Language $Language
    $nounModel = Get-LambekFormModel -Language $Language
    $lemmas = { param([string] $word) Get-LambekNounLemmaSet -Word $word -Language $Language -Dictionary $dictionary -Model $nounModel }
    $wanted = & $lemmas $Asked.Noun
    $owner = { param($text) (((ConvertTo-LambekNormalizedText -Text "$text") -split '[^\p{L}\p{N}]+' | Where-Object { $_ }) | ForEach-Object { if ($_ -in @($general['Owners'])) { '@' } else { $_ } }) -join ' ' }
    $key = {
        param($agent, $name)
        if ($agent -eq 'speaker') { return 'speaker' }
        if (@($general['Me']) -contains (ConvertTo-LambekNormalizedText -Text "$name") -or @($general['Speakers']) -contains (ConvertTo-LambekNormalizedText -Text "$name")) { return 'speaker' }
        return "other:$(& $owner $name)"
    }
    $verb = "verb:$(ConvertTo-LambekNormalizedText -Text "$($Asked.Verb)")"
    $numbers = [ordered]@{}
    foreach ($fact in $Facts) {
        if ($fact.PSObject.Properties['Condition'] -and $fact.Condition) { continue }
        if ($fact.PSObject.Properties['Negated'] -and $fact.Negated) { continue }
        if ((ConvertTo-LambekNormalizedText -Text "$($fact.Action)") -ne $verb) { continue }
        if ($fact.PSObject.Properties['Values']) { $roles = $fact.Values } else { $roles = $fact.Parameters }
        foreach ($name in @($roles.Keys)) {
            $value = [LambekNumberWords]::Digitize((Format-LambekValue -Value $roles[$name]), $Language)
            # ("une voiture", "an apple": one)
            $ones = (@($general['One']) | Where-Object { $_ } | ForEach-Object { [regex]::Escape($_) }) -join '|'
            if ($ones) { $value = [regex]::Replace("$value", "(?i)^(?:$ones)\s+", '1 ') }
            $match = [regex]::Match("$value", '(?<![\p{L}\p{N}])(\d+(?:[.,]\d+)?)\s+(\S.*)$')
            if (-not $match.Success) { continue }
            $words = @($match.Groups[2].Value -split '[^\p{L}]+' | Where-Object { $_ })
            if (@($words | Where-Object { (& $lemmas $_).Overlaps($wanted) }).Count -eq 0) { continue }
            $number = [decimal]::Parse($match.Groups[1].Value.Replace(',', '.'), [cultureinfo]::InvariantCulture)
            # The last told for each one is the one that holds
            $numbers[(& $key $fact.Agent $fact.Name)] = [pscustomobject]@{ Fact = $fact; Number = $number }
            break
        }
    }
    $pick = {
        param($holder, $name)
        if ($holder -eq 'all') { return @($numbers.Values) }
        $wantedKey = & $key $holder $name
        if ($numbers.Contains($wantedKey)) { return @($numbers[$wantedKey]) }
        return @()
    }
    $mine = @(& $pick $Asked.Holder $Asked.Name)
    if ($mine.Count -eq 0) { return $null }
    $culture = [cultureinfo]::InvariantCulture
    try { $culture = [cultureinfo]::GetCultureInfo($Language) } catch { $culture = [cultureinfo]::InvariantCulture }
    $show = { param([decimal] $n) $n.ToString('0.##', $culture) }
    $form = {
        param([decimal] $n)
        # One cat, two cats: the thing counted as the question says it, or as the dictionary has it for one
        $singular = @($general['Singular']) -contains [int] [math]::Abs($n) -and [math]::Abs($n) -eq [math]::Floor([math]::Abs($n))
        if (-not $singular) { return $Asked.Noun }
        $one = @($dictionary.Lemmas((ConvertTo-LambekNormalizedText -Text $Asked.Noun), $Language) | Where-Object { $_.Pos -eq 'n' } | Select-Object -First 1)
        if ($one.Count -gt 0) { return "$($one[0].Lemma)" }
        # (or as the forms of the language read it: "konijnen" is "konijn")
        $tags = $null
        if ($nounModel -and $nounModel.Tags.TryGetValue("$($Asked.Noun)".ToLowerInvariant(), [ref] $tags)) {
            foreach ($tag in @($tags | Where-Object { "$_" -like 'NOUN|*Number=Plur*' })) {
                $lemma = $nounModel.LemmaFor("$($Asked.Noun)".ToLowerInvariant(), $tag)
                if ($lemma) { return "$lemma" }
            }
        }
        return $Asked.Noun
    }
    $used = [System.Collections.Generic.List[object]]::new()
    $calculation = ''
    # (a language whose dialogue was learned has no words written to say it: the number and the thing counted, "3
    # Katzen.", the calculation written out under it when there is one; nothing to say more or fewer with)
    $plainShape = '{0} {1}.'
    if ($Asked.Direction -and -not ($say['CountMore'] -and $say['CountFewer'] -and $say['CountSame'])) { return $null }
    if ($Asked.Direction) {
        $other = @(& $pick 'other' $Asked.Compare)
        if ($other.Count -eq 0) { return $null }
        $a = ($mine | Measure-Object -Property Number -Sum).Sum
        $b = $other[0].Number
        $difference = $a - $b
        # (the larger first: "3 de moins" is 9 - 6 = 3, never 6 - 9 = -3)
        if ($difference -ge 0) { $calculation = "$(& $show $a) - $(& $show $b) = $(& $show $difference)" }
        else { $calculation = "$(& $show $b) - $(& $show $a) = $(& $show (-$difference))" }
        if ($difference -eq 0) { $first = $say['CountSame'] -f (& $show $a), (& $form $a) }
        else {
            $more = $difference -gt 0
            $size = [math]::Abs($difference)
            $first = $say[$(if ($more) { 'CountMore' } else { 'CountFewer' })] -f (& $show $size), (& $form $size)
        }
        foreach ($item in @($mine) + @($other)) { $used.Add($item.Fact) }
    }
    elseif ($mine.Count -eq 1 -and -not $Asked.Total) {
        $first = $(if ($say['Count']) { $say['Count'] } else { $plainShape }) -f (& $show $mine[0].Number), (& $form $mine[0].Number)
        $used.Add($mine[0].Fact)
    }
    else {
        $total = ($mine | Measure-Object -Property Number -Sum).Sum
        $first = $(if ($say['CountTotal']) { $say['CountTotal'] } else { $plainShape }) -f (& $show $total), (& $form $total)
        if ($mine.Count -gt 1) { $calculation = "$(@($mine | ForEach-Object { & $show $_.Number }) -join ' + ') = $(& $show $total)" }
        foreach ($item in $mine) { $used.Add($item.Fact) }
    }
    $first = $first.Substring(0, 1).ToUpperInvariant() + $first.Substring(1)
    if ($Check) { return $first }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add($first)
    foreach ($fact in $used) { $lines.Add("- $(Format-LambekFact -Fact $fact -Language $Language -Register $Register)") }
    if ($calculation) { $lines.Add($calculation) }
    # What the answer rests on, for "pourquoi ?": what was told, down to the rules a number was deduced with
    $leaves = [System.Collections.Generic.List[object]]::new()
    foreach ($fact in $used) { foreach ($leaf in Get-LambekProofLeaf -Fact $fact) { if (-not $leaves.Contains($leaf)) { $leaves.Add($leaf) } } }
    Set-LambekLastProof -Facts $leaves.ToArray() -Calculation $calculation
    # (the number, and what it rests on, kept so that when one of those is taken back it can be said that the number no
    # longer holds: worked out again from what is still told)
    $what = "number:$($Asked.Holder)|$($Asked.Name)|$(ConvertTo-LambekNormalizedText -Text "$($Asked.Noun)")|$($Asked.Verb)|$($Asked.Total)|$($Asked.Direction)|$($Asked.Compare)"
    Add-LambekDerivation -Item $Asked -Key $what -Verdict 'true' -Sentence $first.Trim().TrimEnd('.') -Facts $leaves.ToArray() `
        -Check @{ Kind = 'number'; Asked = $Asked; Language = $Language; Register = $Register; Said = $first }
    return ($lines -join "`n")
}
