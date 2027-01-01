function Resolve-LambekComparisonMessage {
    param([object[]] $Items, [string] $Language)

    # (one said as much as another: at least as much; more is asked a way with a step that says more, and as much is
    # gone back on only by such a way, the other way round)
    $equal = { param($item) [bool] ($item.PSObject.Properties['Equal'] -and $item.Equal) }
    $strict = { param($path) @($path | Where-Object { -not ($_.Item.PSObject.Properties['Equal'] -and $_.Item.Equal) }).Count -gt 0 }

    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $asks = @($Items | Where-Object { $_.Item.Kind -in 'askcompare', 'askdated' })
    # (one question, the last sentence; asked of several, one for each two)
    if (@($asks | Where-Object { -not [object]::ReferenceEquals($_.Sentence, $Items[-1].Sentence) }).Count -gt 0) { return $null }
    $facts = @(foreach ($entry in $Items) { if ($entry.Item.Kind -in 'compare', 'dated') { ConvertTo-LambekComparisonFact -Sentence $entry.Sentence -Item $entry.Item -Language $Language } })
    $known = @(Get-LambekComparisonKnown -Language $Language)
    $k = 0
    $now = @(foreach ($entry in $Items) { if ($entry.Item.Kind -in 'compare', 'dated') { [pscustomobject]@{ Fact = $facts[$k]; Item = $entry.Item }; $k++ } })
    $all = @($known) + @($now)
    $lines = [System.Collections.Generic.List[string]]::new()
    # (with a capital only where the answer starts a sentence with it: "Ja. Rex ist", "Oui : le chat est")
    $model = Get-LambekFormModel -Language $Language
    $sentence = {
        param([string] $text)
        if ("$($data['Yes'])" -match '[.!?]\s*\{0\}') { return $text.Substring(0, 1).ToUpperInvariant() + $text.Substring(1) }
        $first = @($text -split '\s+')[0]
        $reading = @($(if ($model) { $model.Read([string[]] @($first)) }))
        if ($reading.Count -eq 1 -and "$($reading[0].Upos)" -ne 'PROPN') { return $text.Substring(0, 1).ToLowerInvariant() + $text.Substring(1) }
        return $text
    }
    if ($asks.Count -eq 0) {
        # Told: said back; and said at once when it goes back on what was told (more and less than the same one)
        $shape = 'Noted'
        if (-not (Test-LambekKept -What 'Told')) { $shape += 'Here' }
        # (a sentence of several said back once)
        $once = @(Select-LambekComparisonOnce -Items $facts -Key { param($f) "$($f.Joined)" })
        $lines.Add(($say[$shape] -f (@($once | ForEach-Object { Format-LambekFact -Fact $_ -Language $Language -Register 'vous' }) -join ' ')))
        # A correction ("non, en fait Max n'est pas plus grand que Tom") takes back what was told before of the same two,
        # of the same thing or of its contrary ("plus petit"): it is replaced, the journal keeps both, and it is said;
        # then what had been concluded from it and no longer follows
        $gone = [System.Collections.Generic.List[object]]::new()
        foreach ($entry in @($now | Where-Object { $_.Item.Kind -eq 'compare' -and $_.Fact -and -not "$($_.Item.Of)".StartsWith('time:') })) {
            $correcting = $Items | Where-Object { [object]::ReferenceEquals($_.Item, $entry.Item) } | Select-Object -First 1
            if (-not ($correcting -and $correcting.Sentence.PSObject.Properties['Correcting'] -and $correcting.Sentence.Correcting)) { continue }
            $of = @($entry.Item.Of) + @(Get-LambekContraryOf -Word "$($entry.Item.Of)" -Language $Language)
            $two = @("$($entry.Item.Greater.Key)", "$($entry.Item.Smaller.Key)") | Sort-Object
            foreach ($old in @($known | Where-Object { $_.Item.Kind -eq 'compare' -and "$($_.Item.Of)" -in $of })) {
                $both = @("$($old.Item.Greater.Key)", "$($old.Item.Smaller.Key)") | Sort-Object
                if (($both -join '|') -ne ($two -join '|')) { continue }
                if (@($gone | Where-Object { [object]::ReferenceEquals($_, $old.Fact) }).Count -gt 0) { continue }
                $gone.Add($old.Fact)
                Set-LambekToldReplaced -Fact $old.Fact -By $entry.Fact
            }
        }
        if ($gone.Count -gt 0) {
            if ($data['Replaced']) { $lines.Add($data['Replaced']) }
            foreach ($fact in @(Select-LambekComparisonOnce -Items $gone.ToArray() -Key { param($f) "$($f.Joined)|$($f.Text)" })) { $lines.Add("- $(Format-LambekFact -Fact $fact -Language $Language -Register 'vous' -Bare)") }
            $all = @(@($known | Where-Object { $fact = $_.Fact; @($gone | Where-Object { [object]::ReferenceEquals($_, $fact) }).Count -eq 0 }) + @($now))
            $fallen = @(Get-LambekDerivationFallen -Gone $gone.ToArray() -Statements $null -Atoms @{} -Keys @() -Extra $now)
            Add-LambekFallenLine -Lines $lines -Fallen $fallen -Data $data
        }
        # (one done before another and after it is no clash: one may do it more than once)
        # (what a "pourquoi ?" says again: the sentences that cannot be true together, and the contraries of the dictionaries)
        $clashed = $false
        foreach ($entry in @($now | Where-Object { $_.Item.Kind -eq 'compare' -and -not "$($_.Item.Of)".StartsWith('time:') })) {
            $back = Find-LambekComparisonPath -Known $all -Of $entry.Item.Of -From "$($entry.Item.Smaller.Key)" -To "$($entry.Item.Greater.Key)" -Strict:(& $equal $entry.Item) -Language $Language
            if ($back) {
                $lines.Add($data['Clash'])
                $steps = @(Select-LambekComparisonOnce -Items @(@($back) + @($entry)) -Key { param($s) "$($s.Fact.Joined)|$($s.Fact.Text)" })
                foreach ($step in $steps) { $lines.Add("- $(Format-LambekFact -Fact $step.Fact -Language $Language -Register 'vous' -Bare)") }
                $contraries = @(Get-LambekComparisonContrary -Path $steps -Language $Language)
                $consulted = @(foreach ($one in $contraries) { Format-LambekComparisonContrary -Contrary $one -Language $Language })
                foreach ($line in $consulted) { $lines.Add($line) }
                Set-LambekLastProof -Facts @($steps | ForEach-Object { $_.Fact }) -Consulted $consulted -Verdict 'both'
                $clashed = $true
                break
            }
        }
        if (-not $clashed) { Set-LambekLastProof }
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    $ask = $asks[0].Item
    $said = ConvertTo-LambekOtherSide -Text $ask.Said -Language $Language -Register 'vous'
    if (-not $said) { $said = $ask.Said }
    $said = $said.Trim().TrimEnd('.')
    # (each thing told said once, even when the way goes through two of one sentence; a step from two days, both)
    $once = { param($path) @(Select-LambekComparisonOnce -Items @(foreach ($s in @($path)) { if ($s.PSObject.Properties['Steps']) { $s.Steps } else { $s } }) -Key { param($s) "$($s.Fact.Joined)|$($s.Fact.Text)|$(Get-LambekComparisonForm -Item $s.Item)" }) }
    $listed = {
        param($path)
        $shown = @{}
        foreach ($step in (& $once $path)) {
            $line = "- $(Format-LambekFact -Fact $step.Fact -Language $Language -Register 'vous' -Bare)"
            if (-not $shown.ContainsKey($line)) { $shown[$line] = $true; $lines.Add($line) }
        }
    }
    $proof = {
        param($path, [string[]] $concluded, [string] $verdict)
        $steps = & $once $path
        # (a contrary the way goes through: said after what was told, and kept apart, from the dictionaries named)
        $contraries = @(Get-LambekComparisonContrary -Path $steps -Language $Language)
        foreach ($one in $contraries) { $lines.Add((Format-LambekComparisonContrary -Contrary $one -Language $Language)) }
        Set-LambekLastProof -Facts @($steps | ForEach-Object { $_.Fact }) -Conclusion $concluded -Forms @($steps | ForEach-Object { Get-LambekComparisonStepForm -Step $_ }) `
            -Assumed @($contraries | ForEach-Object { $_.Form }) -AssumedFrom @($contraries | ForEach-Object { $_.From }) -Verdict $verdict
    }
    if ($asks.Count -gt 1) {
        # Asked of several at once ("Rex et Max sont-ils plus grands que Tom ?"): yes when it holds for each two, no
        # when it does not hold for one of them; otherwise it may be true or false
        $path = [System.Collections.Generic.List[object]]::new()
        $each = $true
        foreach ($entry in $asks) {
            $way = Find-LambekComparisonPath -Known $all -Of $entry.Item.Of -From "$($entry.Item.Greater.Key)" -To "$($entry.Item.Smaller.Key)" -Strict:(-not (& $equal $entry.Item)) -Language $Language
            if (-not $way) { $each = $false; break }
            foreach ($step in $way) { $path.Add($step) }
        }
        if ($each) {
            $lines.Add(($data['Yes'] -f (& $sentence $said)))
            if ($data['Because']) { $lines.Add($data['Because']) }
            $path = $path.ToArray()
            & $listed $path
            & $proof $path ([string[]] @($asks | ForEach-Object { Get-LambekComparisonForm -Item $_.Item })) 'true'
            return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
        }
        foreach ($entry in $asks) {
            $no = Find-LambekComparisonPath -Known $all -Of $entry.Item.Of -From "$($entry.Item.Smaller.Key)" -To "$($entry.Item.Greater.Key)" -Strict:(& $equal $entry.Item) -Language $Language
            if (-not $no) { continue }
            $lines.Add($data['NoShort'])
            if ($data['Because']) { $lines.Add($data['Because']) }
            & $listed $no
            & $proof $no ([string[]] @(Get-LambekComparisonForm -Item $entry.Item -Not)) 'false'
            return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
        }
        Set-LambekLastProof
        $lines.Add(($data['Unknown'] -f ($say['Quote'] -f $said)))
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    if ($ask.Kind -eq 'askdated') {
        # Done on that day: yes when it was told so; else it may be true or false (one may do a thing on many days)
        $same = @($all | Where-Object { $_.Item.Kind -eq 'dated' -and $_.Item.Of -eq $ask.Of -and "$($_.Item.Who.Key)" -eq "$($ask.Who.Key)" -and $_.Item.Day -eq $ask.Day } | Select-Object -First 1)
        if ($same.Count -gt 0) {
            $lines.Add(($data['Yes'] -f (& $sentence $said)))
            if ($data['Because']) { $lines.Add($data['Because']) }
            & $listed $same
            & $proof $same ([string[]] @(Get-LambekComparisonForm -Item $ask)) 'true'
            return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
        }
        Set-LambekLastProof
        $lines.Add(($data['Unknown'] -f ($say['Quote'] -f $said)))
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    $yes = Find-LambekComparisonPath -Known $all -Of $ask.Of -From "$($ask.Greater.Key)" -To "$($ask.Smaller.Key)" -Strict:(-not (& $equal $ask)) -Language $Language
    # (what is more than another is not less than it: the way the other way round says no; never of what is done
    # before or after another, which one may do more than once)
    $no = $(if ("$($ask.Of)".StartsWith('time:')) { $null } else { Find-LambekComparisonPath -Known $all -Of $ask.Of -From "$($ask.Smaller.Key)" -To "$($ask.Greater.Key)" -Strict:(& $equal $ask) -Language $Language })
    $verdict = Get-LambekVerdict -For ([bool] $yes) -Against ([bool] $no)
    if ($verdict -eq 'both') {
        # Both ways (Rex more than Max, and Max more than Rex): what was told contradicts itself there, neither yes nor
        # no, and both ways are said, each checked as it would be alone
        $lines.Add($data['Contradiction'])
        & $listed (@(@($yes) + @($no)))
        & $proof (@(@($yes) + @($no))) ([string[]] @((Get-LambekComparisonForm -Item $ask), (Get-LambekComparisonForm -Item $ask -Not))) 'both'
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    # (what is concluded, and what it rests on, kept so that what falls with a thing taken back can be said)
    $derive = {
        param($path, [string] $concluded, [string] $verdict)
        if ($ask.Kind -ne 'askcompare' -or -not $concluded) { return }
        Add-LambekDerivation -Item $ask -Key (Get-LambekComparisonForm -Item $ask) -Verdict $verdict -Sentence $concluded `
            -Facts @(& $once $path | ForEach-Object { $_.Fact } | Where-Object { $_ }) -Check @{ Kind = 'compare'; Ask = $ask; Language = $Language }
    }
    if ($verdict -eq 'true') {
        $lines.Add(($data['Yes'] -f (& $sentence $said)))
        if ($data['Because']) { $lines.Add($data['Because']) }
        & $listed $yes
        & $proof $yes (Get-LambekComparisonForm -Item $ask) 'true'
        & $derive $yes $said 'true'
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    if ($verdict -eq 'false') {
        # (no, said as what holds: the other is the one that is more; only "no" when what holds is not that, the other
        # only as much, or as much asked of)
        if (-not (& $equal $ask) -and (& $strict $no)) {
            $back = ConvertTo-LambekOtherSide -Text $ask.Back -Language $Language -Register 'vous'
            if (-not $back) { $back = $ask.Back }
            $lines.Add(($data['No'] -f (& $sentence $back.Trim().TrimEnd('.'))))
            & $derive $no $back.Trim().TrimEnd('.') 'false'
        }
        else { $lines.Add($data['NoShort']) }
        if ($data['Because']) { $lines.Add($data['Because']) }
        & $listed $no
        & $proof $no (Get-LambekComparisonForm -Item $ask -Not) 'false'
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    # (nothing told leads either way: it may be true or false, said so, whether or not anything was told of them)
    Set-LambekLastProof
    $lines.Add(($data['Unknown'] -f ($say['Quote'] -f $said)))
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
}
