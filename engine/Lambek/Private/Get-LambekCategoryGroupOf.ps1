function Get-LambekCategoryGroupOf {
    param([object[]] $Read, [string] $Language)

    # The ones a group told together is made of, each as written ("Rex", "ma soeur"), with the word that joined them
    # and the gender of what was said of them: two different ones at least, none the user
    $model = Get-LambekFormModel -Language $Language
    $members = [System.Collections.Generic.List[object]]::new()
    $genders = [System.Collections.Generic.List[string]]::new()
    foreach ($item in $Read) {
        if (-not $item -or -not $item.PSObject.Properties['Individual'] -or -not $item.Individual -or "$($item.Individual.Key)" -eq 'speaker') { return $null }
        if (@($members | Where-Object { "$($_.Key)" -eq "$($item.Individual.Key)" }).Count -eq 0) { $members.Add($item.Individual) }
        $said = "$($item.Written.Predicate) $($item.Written.Object)".Trim()
        if ($said -and $model) { foreach ($tag in @($model.ReadText($said))) { if ("|$($tag.Feats)|" -match '\|Gender=(\w+)\|') { $genders.Add($Matches[1]) } } }
    }
    if ($members.Count -lt 2) { return $null }
    return [pscustomobject]@{ Members = @($members); Genders = @($genders | Select-Object -Unique) }
}
