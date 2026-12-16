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
