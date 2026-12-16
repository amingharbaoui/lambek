function Get-LambekComparisonContrary {
    param([object[]] $Path, [string] $Language)

    # The contraries a way of comparing goes through ("Rex est plus petit que Max" asked as "plus grand"): each once, as
    # the checker reads it, antonym(grand|petit) (the two in the order of their letters), and where it comes from
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($step in @($Path)) {
        if (-not $step -or -not $step.PSObject.Properties['Turned']) { continue }
        $pair = @("$($step.Item.Of)", "$($step.Turned.Of)") | Sort-Object -CaseSensitive
        $named = Get-LambekContrarySource -Word $pair[0] -Other $pair[1] -Language $Language
        $form = "antonym($($pair[0])|$($pair[1]))"
        if ($seen.Add($form)) { [pscustomobject]@{ Form = $form; Of = "$($step.Item.Of)"; Other = "$($step.Turned.Of)"; From = [pscustomobject]@{ Kind = 'dictionary'; Name = $named; Id = "$($pair[0])<>$($pair[1])" } } }
    }
}
