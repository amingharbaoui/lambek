function Get-LambekMeaning {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Grammar,

        [Parameter(Mandatory)]
        [string] $Language
    )

    # The actions the sentence can mean, by contracting the words' tensors along the reduction (DisCoCat in relations).
    # Only a whole sentence has a meaning
    if (-not $Grammar.IsSentence -or -not $Grammar.PSObject.Properties['Linkage'] -or $Grammar.Linkage.Output -lt 0) { return , [string[]] @() }
    $model = Get-LambekMeaningModel -Language $Language
    $linkage = $Grammar.Linkage

    $words = [System.Collections.Generic.List[string]]::new()
    $types = [System.Collections.Generic.List[string]]::new()
    $bases = [System.Collections.Generic.List[string[]]]::new()
    for ($w = 0; $w -lt @($Grammar.Assignment).Count; $w++) {
        $item = @($Grammar.Assignment)[$w]
        $words.Add($item.Word)
        $types.Add($item.Type)
        $mine = [System.Collections.Generic.List[string]]::new()
        for ($k = 0; $k -lt $linkage.Owners.Count; $k++) { if ($linkage.Owners[$k] -eq $w) { $mine.Add($linkage.Bases[$k]) } }
        $bases.Add($mine.ToArray())
    }
    $pairs = [int[][]] @($linkage.Pairs)
    return , [string[]] $model.Contract($words.ToArray(), $types.ToArray(), $bases.ToArray(), $pairs, $linkage.Output)
}
