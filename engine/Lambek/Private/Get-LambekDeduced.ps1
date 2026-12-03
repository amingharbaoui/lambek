function Get-LambekCoreTermOf {
    param([string] $Core)

    # What a key says, without the day it is about: "pleuvoir(agent("il"))|2026-10-06" is "pleuvoir(agent("il"))"
    $bar = $Core.LastIndexOf('|')
    if ($bar -lt 0) { return $Core }
    return $Core.Substring(0, $bar)
}

function Get-LambekCoreDayOf {
    param([string] $Core)

    $bar = $Core.LastIndexOf('|')
    if ($bar -lt 0) { return '' }
    return $Core.Substring($bar + 1)
}

function Set-LambekCondition {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes an object in memory only.')]
    [CmdletBinding()]
    param(
        # What holds when the condition does: "je prends le bus"
        [Parameter(Mandatory)]
        [pscustomobject] $Statement,

        # The condition: "il pleut"
        [Parameter(Mandatory)]
        [pscustomobject] $Condition
    )

    # "s'il pleut, je prends le bus" is one thing told: a rule. It keeps what it says when it holds (Then), and its key
    # is the condition and that together: if(cond(...), then(...)). It is never a thing told on its own
    $key = { param($fact) if ($fact.PSObject.Properties['Core'] -and $fact.Core) { "$($fact.Core)" } else { "$($fact.Form)|" } }
    $then = & $key $Statement
    $if = Get-LambekCoreTermOf -Core (& $key $Condition)
    if ($Condition.PSObject.Properties['Negated'] -and $Condition.Negated) { $if = "not($if)" }
    $Statement | Add-Member -NotePropertyName Condition -NotePropertyValue $Condition -Force
    $Statement | Add-Member -NotePropertyName Then -NotePropertyValue $then -Force
    $Statement | Add-Member -NotePropertyName ThenForm -NotePropertyValue "$($Statement.Form)" -Force
    $Statement | Add-Member -NotePropertyName Core -NotePropertyValue "if(cond($if), then($(Get-LambekCoreTermOf -Core $then)))|$(Get-LambekCoreDayOf -Core $then)" -Force
    $Statement.Form = "if($($Condition.Form), $($Statement.Form))"
}

function Test-LambekHold {
    param([pscustomobject] $Fact, [pscustomobject] $Condition)

    # A thing held says what the condition says: the same verb, the same one, the same complements in any order,
    # the same sign; and the same day when the condition names one
    if ($Fact.PSObject.Properties['Condition'] -and $Fact.Condition) { return $false }
    if (-not $Fact.PSObject.Properties['Core'] -or -not $Fact.Core -or -not $Condition.PSObject.Properties['Core'] -or -not $Condition.Core) { return $false }
    if ([bool] ($Fact.PSObject.Properties['Negated'] -and $Fact.Negated) -ne [bool] ($Condition.PSObject.Properties['Negated'] -and $Condition.Negated)) { return $false }
    $plain = { param($core) ConvertTo-LambekNormalizedText -Text ([LambekBoard]::Canonical((Get-LambekCoreTermOf -Core "$core"))) }
    if ((& $plain $Fact.Core) -cne (& $plain $Condition.Core)) { return $false }
    $day = Get-LambekCoreDayOf -Core "$($Condition.Core)"
    return (-not $day -or $day -eq (Get-LambekCoreDayOf -Core "$($Fact.Core)"))
}

function Get-LambekDeduced {
    [CmdletBinding()]
    param(
        # Everything held: things told, and rules told ("s'il pleut, je prends le bus")
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Facts
    )

    # What follows from what was told, by the rules told: a rule whose condition is held gives what it says, deduced,
    # resting on the rule and on the thing that made it hold (modus ponens, again and again until nothing new comes).
    # Everything deduced goes on the blackboard as deduced, with what it rests on; nothing deduced is ever told
    $rules = @($Facts | Where-Object { $_.PSObject.Properties['Condition'] -and $_.Condition })
    if ($rules.Count -eq 0) { return @($Facts) }
    $board = Get-LambekBoard
    $board.Drop('logic')
    $known = [System.Collections.Generic.List[object]]::new()
    foreach ($fact in $Facts) { if (-not ($fact.PSObject.Properties['Condition'] -and $fact.Condition)) { $known.Add($fact) } }
    $made = [System.Collections.Generic.HashSet[string]]::new()
    $hash = { param($item) [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($item) }
    for ($round = 0; $round -lt 8; $round++) {
        $more = $false
        foreach ($rule in $rules) {
            foreach ($fact in @($known.ToArray())) {
                $entry = $board.Entry($fact)
                if ($entry -and $entry.Status -eq 'imagined') { continue }
                if (-not (Test-LambekHold -Fact $fact -Condition $rule.Condition)) { continue }
                if (-not $made.Add("$(& $hash $rule)|$(& $hash $fact)")) { continue }
                # The same thing deduced in another way is kept once
                if (@($known | Where-Object { $_.PSObject.Properties['Core'] -and "$($_.Core)" -ceq "$($rule.Then)" -and [bool] ($_.PSObject.Properties['Negated'] -and $_.Negated) -eq [bool] ($rule.PSObject.Properties['Negated'] -and $rule.Negated) }).Count -gt 0) { continue }
                $deduced = $rule.PSObject.Copy()
                foreach ($name in 'Condition', 'Then', 'ThenForm', 'Hash', 'PreviousHash', 'ReasonFor') { $deduced.PSObject.Properties.Remove($name) }
                $deduced | Add-Member -NotePropertyName Core -NotePropertyValue "$($rule.Then)" -Force
                $deduced | Add-Member -NotePropertyName Form -NotePropertyValue "$($rule.ThenForm)" -Force
                $deduced | Add-Member -NotePropertyName Deduced -NotePropertyValue $true -Force
                $deduced | Add-Member -NotePropertyName Basis -NotePropertyValue @($rule, $fact) -Force
                $ids = [int[]] @(@($rule, $fact) | ForEach-Object { $board.Entry($_) } | Where-Object { $_ } | ForEach-Object { $_.Id })
                $day = $null
                if ($deduced.PSObject.Properties['Told'] -and $deduced.Told) { $day = "$($deduced.Told)" }
                [void] $board.Put($deduced, 'deduced', 'logic', $day, "$($deduced.Core)", [bool] ($deduced.PSObject.Properties['Negated'] -and $deduced.Negated), $null, "$($deduced.Form)", $ids)
                $known.Add($deduced)
                $more = $true
            }
        }
        if (-not $more) { break }
    }
    return @(@($rules) + @($known))
}

function Get-LambekProofLeaf {
    param([pscustomobject] $Fact)

    # What a thing deduced rests on in the end: the things and rules told, each once
    $leaves = [System.Collections.Generic.List[object]]::new()
    $walk = {
        param($item)
        if ($item.PSObject.Properties['Deduced'] -and $item.Deduced) { foreach ($basis in @($item.Basis)) { & $walk $basis } }
        elseif (-not $leaves.Contains($item)) { $leaves.Add($item) }
    }
    & $walk $Fact
    # (said in the order they were told)
    $board = Get-LambekBoard
    return @($leaves.ToArray() | Sort-Object -Stable { $entry = $board.Entry($_); if ($entry) { $entry.Id } else { [int]::MaxValue } })
}

function Get-LambekFactCore {
    param([object] $Fact)

    # A thing told in the shape a checker reads it: as it is held, "pleuvoir(agent("il"))|", and inside not(...) when it
    # was told in the negative ("il ne pleut pas"); '' for a fact with no such shape
    if (-not $Fact -or -not $Fact.PSObject.Properties['Core'] -or -not $Fact.Core) { return '' }
    $core = "$($Fact.Core)"
    if ($Fact.PSObject.Properties['Negated'] -and $Fact.Negated) {
        $bar = $core.LastIndexOf('|')
        if ($bar -ge 0 -and $core.Substring($bar).IndexOfAny([char[]] '()') -lt 0) { return "not($($core.Substring(0, $bar)))$($core.Substring($bar))" }
        return "not($core)"
    }
    return $core
}

function Get-LambekVerdict {
    [OutputType([string])]
    param([bool] $For, [bool] $Against)

    # What an answer is, in the four values of Belnap, from whether something told says so and whether something told
    # says not: true, false, both (what was told contradicts itself there), none (it is not known). One definition for
    # every part that answers (LambekVerdict, as the board uses it)
    return [LambekVerdict]::Of($For, $Against)
}

function Add-LambekDerivation {
    param(
        [object] $Item,
        [string] $Verdict,
        [string] $Sentence,
        [object[]] $Facts,
        # What the conclusion is, the same however it was asked (else the shape of the item, for the categories)
        [string] $Key,
        # How it is worked out again when what it rested on is taken back, by the part that answered it: a comparison
        # (@{ Kind = 'compare'; Ask; Language }) or a belief (@{ Kind = 'belief'; Entry; Language }); else the categories
        [hashtable] $Check
    )

    # What was concluded in this conversation, and the things told it rested on: the graph of what holds by what, so that
    # when one of them is taken back, it can be said which conclusions fell with it ("Rex aboie" rested on "Rex est un
    # chien"). Only what was answered yes or no of someone, with the sentence it was said in
    if ($Verdict -notin 'true', 'false' -or -not $Sentence -or @($Facts).Count -eq 0) { return }
    if ($null -eq $script:Derivations) { $script:Derivations = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance) }
    $here = Get-LambekTold
    if (-not $script:Derivations.ContainsKey($here)) { $script:Derivations[$here] = [System.Collections.Generic.List[object]]::new() }
    $list = $script:Derivations[$here]
    # (asked again: the last answer stands for it)
    $key = $(if ($Key) { $Key } else { Get-LambekCategorySignature -Item $Item })
    for ($i = $list.Count - 1; $i -ge 0; $i--) { if ($list[$i].Key -eq $key) { $list.RemoveAt($i) } }
    $list.Add([pscustomobject]@{ Key = $key; Item = $Item; Verdict = $Verdict; Sentence = $Sentence; Facts = @($Facts); Check = $Check; Opposite = $false })
}

function Get-LambekDerivationVerdict {
    param(
        [object] $Derivation,
        # (what is told now and not kept yet, as entries {Fact; Item}: a correction, read with what is still told)
        [object[]] $Extra
    )

    # What a conclusion of a comparison or of a belief is now, worked out again by the part that answered it from what
    # is still told: true, false, both or none (Get-LambekVerdict)
    $check = $Derivation.Check
    if ($check.Kind -eq 'compare') {
        $ask = $check.Ask
        $all = @(@(Get-LambekComparisonKnown -Language $check.Language) + @($Extra | Where-Object { $_ -and $_.Item.Kind -in 'compare', 'dated' }))
        $equal = [bool] ($ask.PSObject.Properties['Equal'] -and $ask.Equal)
        $yes = Find-LambekComparisonPath -Known $all -Of $ask.Of -From "$($ask.Greater.Key)" -To "$($ask.Smaller.Key)" -Strict:(-not $equal) -Language $check.Language
        $no = $(if ("$($ask.Of)".StartsWith('time:')) { $null } else { Find-LambekComparisonPath -Known $all -Of $ask.Of -From "$($ask.Smaller.Key)" -To "$($ask.Greater.Key)" -Strict:$equal -Language $check.Language })
        return Get-LambekVerdict -For ([bool] $yes) -Against ([bool] $no)
    }
    if ($check.Kind -eq 'count') {
        return Resolve-LambekCountQuestion -Ask $check.Ask -Language $check.Language -Check
    }
    if ($check.Kind -eq 'number') {
        # (counted again from everything still held, as the question was answered: the same number holds, another one
        # says the contrary, none is not known)
        $told = @((Get-LambekTold).ToArray())
        $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
        $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here })
        $all = @(Get-LambekDeduced -Facts (@($told) + @($before)))
        $again = Get-LambekCountAnswer -Asked $check.Asked -Facts (@($before) + @($all | Where-Object { $before -notcontains $_ })) -Language $check.Language -Register $check.Register -Check
        if (-not $again) { return 'none' }
        return $(if ("$again" -ceq "$($check.Said)") { 'true' } else { 'false' })
    }
    if ($check.Kind -eq 'exist') {
        $again = Get-LambekExistAnswer -Noun $check.Noun -Language $check.Language -Check
        if (-not $again) { return 'none' }
        return $(if ("$again" -ceq "$($check.Said)") { 'true' } else { 'false' })
    }
    if ($check.Kind -eq 'belief') {
        return Resolve-LambekCategoryBelief -Items @($check.Entry) -Known @(Get-LambekCategoryKnown -Language $check.Language) -Language $check.Language -Check
    }
    return 'none'
}

function Get-LambekDerivationFallen {
    param(
        [object[]] $Gone,
        [object] $Statements,
        [hashtable] $Atoms,
        [string[]] $Keys,
        # (what is told now and not kept yet, for a conclusion worked out again by its own part: Get-LambekDerivationVerdict)
        [object[]] $Extra
    )

    # The conclusions of this conversation that rested on a thing taken back and no longer follow from what is still told
    # (each worked out again: one that still holds by something else stays). They are forgotten as concluded; each says
    # whether what is told now says the contrary of it (Opposite)
    if ($null -eq $script:Derivations -or @($Gone).Count -eq 0) { return @() }
    $here = Get-LambekTold
    if (-not $script:Derivations.ContainsKey($here)) { return @() }
    $list = $script:Derivations[$here]
    $same = {
        param($a, $b)
        if ([object]::ReferenceEquals($a, $b)) { return $true }
        $hashA = $(if ($a.PSObject.Properties['Hash'] -and $a.Hash) { "$($a.Hash)" } else { '' })
        $hashB = $(if ($b.PSObject.Properties['Hash'] -and $b.Hash) { "$($b.Hash)" } else { '' })
        if ($hashA -and $hashB) { return $hashA -eq $hashB }
        return "$($a.Text)" -eq "$($b.Text)" -and "$($a.Told)" -eq "$($b.Told)"
    }
    $fallen = [System.Collections.Generic.List[object]]::new()
    for ($i = $list.Count - 1; $i -ge 0; $i--) {
        $derivation = $list[$i]
        $rested = @($derivation.Facts | Where-Object { $fact = $_; @($Gone | Where-Object { & $same $fact $_ }).Count -gt 0 })
        if ($rested.Count -eq 0) { continue }
        $opposite = $false
        if ($derivation.PSObject.Properties['Check'] -and $derivation.Check) {
            # (a comparison or a belief: worked out again by its own part; what now says both still says it)
            $now = Get-LambekDerivationVerdict -Derivation $derivation -Extra $Extra
            $still = $now -in $derivation.Verdict, 'both'
            $opposite = $now -in 'true', 'false' -and $now -ne $derivation.Verdict
        }
        else {
            $individual = $(if ($derivation.Item.Individual) { "$($derivation.Item.Individual.Key)" } else { '' })
            $still = $null
            # (none given: what is taken back is no thing one is, which a conclusion of the categories rested on)
            if ($null -eq $Statements) { $still = $true }
            elseif ([LambekCategories]::Satisfiable($Statements)) {
                $still = [LambekCategories]::Shortest($Statements, (Get-LambekCategoryOpposite -Item $derivation.Item -Atoms $Atoms -Individual $individual -No:($derivation.Verdict -eq 'false')), $Keys, [LambekCategories]::DefaultBudget)
                if (-not $still) { $opposite = [bool] [LambekCategories]::Shortest($Statements, (Get-LambekCategoryOpposite -Item $derivation.Item -Atoms $Atoms -Individual $individual -No:($derivation.Verdict -ne 'false')), $Keys, [LambekCategories]::DefaultBudget) }
            }
        }
        if (-not $still) {
            $derivation.Opposite = $opposite
            # (one said as the very thing taken back, "Max est plus grand que Tom" for "Tom n'est pas plus grand que
            # Max": no longer held, and not said again)
            $plain = ConvertTo-LambekNormalizedText -Text "$($derivation.Sentence)"
            $derivation | Add-Member -NotePropertyName Same -NotePropertyValue (@($Gone | Where-Object { $_.PSObject.Properties['Text'] -and (ConvertTo-LambekNormalizedText -Text "$($_.Text)") -eq $plain }).Count -gt 0) -Force
            $fallen.Insert(0, $derivation)
            $list.RemoveAt($i)
        }
    }
    return @($fallen)
}

function Add-LambekFallenLine {
    param([System.Collections.Generic.List[string]] $Lines, [object[]] $Fallen, [System.Collections.IDictionary] $Data)

    # What had been concluded and no longer holds, said after what was taken back: "Ce que j'en avais conclu ne tient
    # plus : - Rex aboie." A language that learned no sentence for it says it does not know them now ("No se."), only
    # of those that what is told now does not say the contrary of
    $header = $Data['Fallen']
    $said = @($Fallen | Where-Object { -not ($_.PSObject.Properties['Same'] -and $_.Same) })
    if (-not $header) {
        $unknown = "$($Data['Unknown'])"
        if (-not $unknown -or $unknown -match '\{0\}') { return }
        $header = $unknown
        $said = @($said | Where-Object { -not $_.Opposite })
    }
    if ($said.Count -eq 0) { return }
    $Lines.Add($header)
    foreach ($one in $said) { $Lines.Add("- $($one.Sentence.Substring(0, 1).ToUpperInvariant())$($one.Sentence.Substring(1)).") }
}

function Get-LambekLastProof {
    # What the last answer of this conversation rested on, for "pourquoi ?" (each chat has its own conversation)
    if ($null -eq $script:LastProofs) { $script:LastProofs = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance) }
    $here = Get-LambekTold
    if ($script:LastProofs.ContainsKey($here)) { return $script:LastProofs[$here] }
    return $null
}

function Set-LambekLastProof {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Keeps a value in memory only.')]
    # (Read: what was read, not told, with where it was read and the day: a fact of Wikidata. Conclusion: what the answer
    # says, in the shape of the facts it rests on ("category(is|name:socrate|mortel)"), for a checker that works it out
    # again from them alone. Forms: the facts as the reasoning read them, when it read them in another shape than the
    # one they are held in: "Marie est une etudiante" held as a thing told, read as "category(is|name:marie|etudiant)")
    # Assumed: what the answer supposes without it being told ("et si Tom etait un chat ?"), in the same shape as Forms
    # Consulted: what a source that is no one said for it, as the answer said it ("D'apres le dictionnaire, ..."), so
    # that a "pourquoi ?" says it again, apart from what was told
    # AssumedFrom: where each thing assumed comes from, in the same order (the dictionary named, or the words themselves)
    # Least: whether no fewer sentences could give the answer, and below how many that was checked (LambekCategoryProof)
    # Verdict: what the answer was, in the four values (Get-LambekVerdict), when the part that answered says it: "both"
    # rests on what contradicts itself, each side checked
    param([object[]] $Facts = @(), [string] $Calculation = '', [string[]] $Said = @(), [object[]] $Read = @(), [string[]] $Conclusion = @(), [string[]] $Forms = @(), [string[]] $Assumed = @(), [string[]] $Consulted = @(), [object[]] $AssumedFrom = @(), [object] $Least = $null, [string] $Verdict = '')

    if ($null -eq $script:LastProofs) { $script:LastProofs = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance) }
    $here = Get-LambekTold
    if (@($Facts).Count -eq 0 -and @($Said).Count -eq 0 -and @($Read).Count -eq 0) { [void] $script:LastProofs.Remove($here); return }
    $assumedNow = @($Assumed | Where-Object { $_ })
    $script:LastProofs[$here] = [pscustomobject]@{ Facts = @($Facts); Calculation = $Calculation; Said = @($Said); Read = @($Read); Conclusion = @($Conclusion); Forms = @($Forms); Assumed = $assumedNow; Consulted = @($Consulted | Where-Object { $_ }); Sources = @(Get-LambekProofSource -Facts $Facts -Said $Said -Read $Read -Assumed $assumedNow -AssumedFrom $AssumedFrom -Calculation $Calculation)
        Least = $(if ($Least) { [pscustomobject]@{ Least = [bool] $Least.Least; Checked = [int] $Least.Checked } } else { $null }); Verdict = $Verdict
    }
}

function Get-LambekProofSource {
    param([object[]] $Facts = @(), [string[]] $Said = @(), [object[]] $Read = @(), [string[]] $Assumed = @(), [object[]] $AssumedFrom = @(), [string] $Calculation = '')

    # Where each thing an answer rests on comes from, one for each, the same shape for all: told by the user (here, or in
    # a conversation before, with the line of the journal that holds it), read (Wikidata, with the day the data was
    # read), found in a dictionary (named), said by the words themselves, assumed, or worked out. What two things share a
    # line of the journal is one thing told, whatever holds it (the conversation and the journal hold the same)
    $here = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    foreach ($fact in @((Get-LambekTold).ToArray())) { [void] $here.Add($fact) }
    foreach ($fact in @($Facts)) {
        if ($null -eq $fact) { continue }
        $hash = $(if ($fact.PSObject.Properties['Hash'] -and $fact.Hash) { "$($fact.Hash)" } else { '' })
        $day = $(if ($fact.PSObject.Properties['Told'] -and $fact.Told) { "$($fact.Told)" } else { '' })
        $text = $(if ($fact.PSObject.Properties['Text'] -and $fact.Text) { "$($fact.Text)" } else { '' })
        [pscustomobject]@{ Kind = 'told'; Name = $(if ($here.Contains($fact)) { 'here' } else { 'before' }); Id = $hash; Day = $day; Text = $text }
    }
    foreach ($line in @($Said | Where-Object { $_ })) { [pscustomobject]@{ Kind = 'told'; Name = 'here'; Id = ''; Day = ''; Text = "$line" } }
    foreach ($read in @($Read | Where-Object { $_ })) {
        $get = { param($name) $(if ($read.PSObject.Properties[$name]) { "$($read.$name)" } else { '' }) }
        [pscustomobject]@{ Kind = 'read'; Name = (& $get 'Source'); Id = (& $get 'Id'); Day = (& $get 'Day'); Text = (& $get 'Line') }
    }
    for ($i = 0; $i -lt @($Assumed).Count; $i++) {
        $from = $(if ($i -lt @($AssumedFrom).Count) { @($AssumedFrom)[$i] } else { $null })
        if ($from) { [pscustomobject]@{ Kind = "$($from.Kind)"; Name = "$($from.Name)"; Id = "$($from.Id)"; Day = ''; Text = "$(@($Assumed)[$i])" } }
        else { [pscustomobject]@{ Kind = 'assumed'; Name = ''; Id = ''; Day = ''; Text = "$(@($Assumed)[$i])" } }
    }
    if ($Calculation) { [pscustomobject]@{ Kind = 'calculation'; Name = ''; Id = ''; Day = ''; Text = $Calculation } }
}

function Format-LambekInline {
    param([string] $Text, [string] $Language)

    # A sentence said inside another one: without its full stop, and without its capital when it starts with a small word
    # ("Il pleut." in "s'il pleut, ..."); a name keeps its capital
    $Text = "$Text".Trim().TrimEnd('.')
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $small = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($key in 'Speakers', 'Addressee', 'Pronouns', 'Determiners', 'Owners') { foreach ($word in @($general[$key])) { if ($word) { [void] $small.Add("$word") } } }
    if ($general['OtherSide']) {
        foreach ($word in @($general['OtherSide']['Second'])) { if ($word) { [void] $small.Add("$word") } }
        foreach ($word in @($general['OtherSide']['Words'].Values)) { if ($word) { [void] $small.Add("$word") } }
    }
    [void] $small.Remove('i')
    $first = [regex]::Match($Text, '^[\p{L}]+')
    if ($first.Success -and $small.Contains((ConvertTo-LambekNormalizedText -Text $first.Value))) { $Text = $Text.Substring(0, 1).ToLowerInvariant() + $Text.Substring(1) }
    return $Text
}

function Get-LambekOnlyIf {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Asked,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Facts,

        [Parameter(Mandatory)]
        [string] $Language,

        [string] $Register = 'vous'
    )

    # Nothing held answers the question, but a rule told would if its condition held: "s'il pleut, je prends le bus"
    # answers "est-ce que je prends le bus ?" only if it rains. It is said so, with the rule, and what was not told
    $rules = @($Facts | Where-Object { $_.PSObject.Properties['Condition'] -and $_.Condition })
    if ($rules.Count -eq 0) { return $null }
    $held = @($Facts | Where-Object { -not ($_.PSObject.Properties['Condition'] -and $_.Condition) })
    $supposed = foreach ($rule in $rules) {
        $then = $rule.PSObject.Copy()
        foreach ($name in 'Condition', 'Then', 'ThenForm', 'Hash', 'PreviousHash', 'ReasonFor') { $then.PSObject.Properties.Remove($name) }
        $then | Add-Member -NotePropertyName Core -NotePropertyValue "$($rule.Then)" -Force
        $then | Add-Member -NotePropertyName Form -NotePropertyValue "$($rule.ThenForm)" -Force
        $then | Add-Member -NotePropertyName Deduced -NotePropertyValue $true -Force
        $then | Add-Member -NotePropertyName Basis -NotePropertyValue @($rule) -Force
        $then | Add-Member -NotePropertyName Supposed -NotePropertyValue $true -Force
        $then
    }
    $supposed = @($supposed)
    $answers = @(Find-LambekTold -Asked $Asked -Facts (@($held) + $supposed) | Where-Object { $supposed -contains $_.Fact })
    if ($answers.Count -eq 0) { return $null }
    $lexicon = Get-LambekLexicon -Language $Language
    $say = $lexicon.Dialogue.Say
    $general = $lexicon.Dialogue['General']
    $lines = [System.Collections.Generic.List[string]]::new()
    $used = [System.Collections.Generic.List[object]]::new()
    foreach ($answer in $answers) {
        $rule = @($answer.Fact.Basis)[0]
        if ($used.Contains($rule)) { continue }
        $used.Add($rule)
        $if = Get-LambekFactSentence -Fact $rule.Condition -Register $Register
        $then = Get-LambekFactSentence -Fact $rule -Register $Register
        if ($if) { $if = Format-LambekInline -Text $if -Language $Language } else { $if = $say['Quote'] -f "$($rule.Condition.Text)".Trim() }
        # (a rule that cannot be said back is quoted as it was told)
        if ($if -and $then -and $say['OnlyIf']) { $line = $say['OnlyIf'] -f (Format-LambekFact -Fact $rule -Language $Language -Register $Register), $if }
        else { $line = $say['OnlyIfQuoted'] -f ($say['IfThen'] -f "$($rule.Condition.Text)".Trim(), "$($rule.Text)".Trim()), $if }
        if ($general -and $general['Elide']) { foreach ($pair in $general['Elide'].GetEnumerator()) { $line = [regex]::Replace($line, "(?<!\p{L})$([regex]::Escape($pair.Key))(?!\p{L})", $pair.Value) } }
        $lines.Add($line)
    }
    Set-LambekLastProof -Facts $used.ToArray()
    return ($lines -join "`n")
}
