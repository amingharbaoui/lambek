function Test-LambekRelationGender {
    # Whether the people given by a relation that goes both ways are what the word asks: Wikidata has one relation for a
    # brother and a sister, one for a husband and a wife, and "who is the brother of Serena Williams?" is not her sister.
    # Asked online (-Unseen), the people given are known by their name alone: only a word that says neither is answered.
    # A word whose gender is not known is not answered, except the name of the relation itself ("sibling")
    param([Parameter(Mandatory)] [string] $Word, [Parameter(Mandatory)] [string] $Property, [Parameter(Mandatory)] [string] $Language, [string[]] $Things, [switch] $Unseen)

    $base = Get-LambekFactBase -Language $Language
    if (-not $base -or -not $base.Mutual($Property)) { return $true }
    $genders = @($Things | ForEach-Object { $thing = $base.Thing($_); if ($thing) { $thing.Values('P21') | ForEach-Object Value } } | Where-Object { $_ } | Select-Object -Unique)
    if ($genders.Count -eq 0 -and -not $Unseen) { return $true }
    $plain = [LambekFacts]::Plain($Word)
    if (@(Get-LambekPropertyName -Language $Language | Where-Object { $_.Property -eq $Property -and $_.Label -and $_.Plain -eq $plain }).Count -gt 0) { return $true }
    $asked = @(Get-LambekWordGender -Word $Word -Property $Property -Language $Language)
    if ($Unseen) { return $asked.Count -gt 1 }
    return $asked.Count -gt 0 -and @($genders | Where-Object { $_ -notin $asked }).Count -eq 0
}
