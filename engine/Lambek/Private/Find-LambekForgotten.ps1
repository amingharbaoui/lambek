function Find-LambekForgotten {
    param([string] $Clause, [string] $Language)

    # What was told that the sentence to forget says, the same whatever words said it: one compared with another
    # ("Max est plus grand que Tom"), its verb said last too ("dass Max groesser als Tom ist"); what someone believes
    # ("Alice croit que Rex est un chien"); how many of a kind ("au moins trois chats sont noirs"); a thing one is or
    # does, or a rule ("Rex est un chien", "tous les chiens aboient"). Nothing when the sentence reads as none of them; nothing found (Gone empty) when it reads as one that
    # was not told
    $sentence = ($Clause.Trim() -replace '[.!?;]+$', '').Trim()
    if (-not $sentence) { return $null }
    $read = $false
    # (one compared with another, or done on a day)
    # (its verb said last, as after "dass": said again with the verb after the one it is about, as a sentence alone)
    $words = @($sentence -split '\s+' | Where-Object { $_ })
    $tries = @($sentence)
    $alone = $sentence
    if ($words.Count -ge 3) {
        $model = Get-LambekFormModel -Language $Language
        $last = $(if ($model) { @($model.Read([string[]] $words))[-1] } else { $null })
        if ($last -and "$($last.Upos)" -in 'VERB', 'AUX') { $alone = (@($words[0], $words[-1]) + @($words[1..($words.Count - 2)])) -join ' '; $tries += $alone }
    }
    foreach ($try in $tries) {
        $pairs = @(Read-LambekComparison -Sentence $try -Language $Language | Where-Object { $_ -and $_.Kind -in 'compare', 'dated' })
        if ($pairs.Count -eq 0) { continue }
        $read = $true
        $forms = @($pairs | ForEach-Object { Get-LambekComparisonForm -Item $_ })
        $gone = @(Get-LambekComparisonKnown -Language $Language | Where-Object { (Get-LambekComparisonForm -Item $_.Item) -cin $forms } | ForEach-Object { $_.Fact })
        if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $try } }
        break
    }
    # (how many there are of a thing: "il y a 3 chats")
    $exists = @(Get-LambekExistWord -Language $Language)
    # (its verb said last too: "dass es 3 Katzen gibt", "dat er 3 katten zijn")
    if ($exists.Count -gt 0) {
        foreach ($try in $tries) {
            $said = [pscustomobject]@{ Original = $try; Text = $try; Question = $false }
            $there = Read-LambekExistTold -Sentence $said -Tokens ([string[]] @(ConvertTo-LambekExistToken -Text $try)) -Exists $exists -Language $Language
            if (-not $there) { continue }
            $read = $true
            $gone = @(Get-LambekExistTold -Thing $there.Thing -Language $Language | Where-Object { "$(Get-LambekExistValue -Fact $_ -Name 'number')" -eq "$($there.Number)" })
            if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $sentence } }
            break
        }
    }
    # (how many of a kind: "au moins trois chats sont noirs")
    $counting = Read-LambekCategoryTagged -Sentence $sentence -Language $Language -Counting
    if ($counting -and $counting.PSObject.Properties['Count'] -and $counting.Kind -in 'some', 'count') {
        $read = $true
        $form = ConvertTo-LambekCountForm -Item $counting
        $gone = @(Get-LambekCountKnown -Language $Language | Where-Object { (ConvertTo-LambekCountForm -Item $_.Item) -ceq $form } | ForEach-Object { $_.Fact })
        if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $sentence } }
    }
    $known = @(Get-LambekCategoryKnown -Language $Language)
    $match = {
        param($item)
        $signature = Get-LambekCategorySignature -Item $item
        @($known | Where-Object { (Get-LambekCategorySignature -Item $_.Item) -ceq $signature } | ForEach-Object { $_.Fact })
    }
    # (what someone believes, or does not; a rule told with "si", or one of two things told with "ou")
    $whole = Read-LambekCategorySentence -Sentence $sentence -Language $Language
    if ($whole -and $whole.Kind -in 'believe', 'notbelieve', 'if', 'or') {
        $read = $true
        $gone = @(& $match $whole)
        if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $sentence } }
    }
    # (a thing one is or does, or a rule)
    $item = Read-LambekCategoryClause -Sentence $sentence -Language $Language
    if ($item) {
        $read = $true
        $gone = @(& $match $item)
        if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $alone } }
    }
    if (-not $read) { return $null }
    # (read, and nothing told says it: only said when nothing told has all its words either, else it may have been told
    # in a way that cannot be forgotten yet; said so then)
    $plain = { param($text) @((ConvertTo-LambekNormalizedText -Text "$text") -split '[^\p{L}\p{N}]+' | Where-Object { $_.Length -ge 3 }) }
    $asked = @(& $plain $sentence | Select-Object -Unique)
    $all = @(@((Get-LambekTold).ToArray()) + @((Get-LambekToldJournal).ToArray()) | Where-Object { $_ -and -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) })
    $near = @($all | Where-Object { $seen = @(& $plain $(if ($_.PSObject.Properties['Text']) { $_.Text })); $asked.Count -gt 0 -and @($asked | Where-Object { $_ -notin $seen }).Count -eq 0 })
    return [pscustomobject]@{ Gone = @(); Near = ($near.Count -gt 0); Said = $alone }
}
