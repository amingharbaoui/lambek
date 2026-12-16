function Add-LambekCategoryAssumed {
    param([System.Collections.Generic.List[object]] $Premises, [object[]] $Items, [string] $Language)

    # What the premises assume, added to them, with the sentences of the message (Items) read too:
    $all = @($Premises | ForEach-Object { $_.Item }) + @($Items)
    # what the words say by themselves: "le cerisier" is a cerisier, "this shape" a shape. Never told, so never cited
    # as told: a proof keeps it apart, as what the answer assumes
    foreach ($implied in @(Get-LambekCategoryImplied -Items $all -Language $Language)) {
        $Premises.Add([pscustomobject]@{ Fact = $null; Item = $implied })
    }
    # what the dictionary says one word is a kind of, so a rule about chats reaches a siamois. Never told either, and
    # said with the dictionary named, so it can be seen and gainsaid
    $all = @($Premises | ForEach-Object { $_.Item }) + @($Items)
    foreach ($circle in @(Get-LambekCategoryCircle -Items $all -Language $Language)) {
        $Premises.Add([pscustomobject]@{ Fact = $null; Item = $circle })
    }
    # and what the dictionaries say is the contrary of a word ("petit" of "grand"): nothing is both. Never told either,
    # said with the dictionaries named
    $all = @($Premises | ForEach-Object { $_.Item }) + @($Items)
    foreach ($contrary in @(Get-LambekCategoryContrary -Items $all -Language $Language)) {
        $Premises.Add([pscustomobject]@{ Fact = $null; Item = $contrary })
    }
}
