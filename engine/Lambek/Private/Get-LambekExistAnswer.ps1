function Get-LambekExistAnswer {
    param(
        [string] $Noun,
        [string] $Language,
        # Only the first line of the answer, nothing said nor kept: for a number worked out again (Get-LambekDerivationVerdict)
        [switch] $Check
    )

    # The number told of the thing, with the sentence it was told in; or that it was not told
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $found = @(Get-LambekExistTold -Thing $Noun -Language $Language)
    if ($Check -and $found.Count -eq 0) { return $null }
    if ($found.Count -eq 0) {
        Set-LambekLastProof
        # ("cela ne m'a pas ete dit"; where the language has learned no words for it, that it is not known)
        $unknown = $(if ($say['NotTold']) { $say['NotTold'] } else { $say['NotKnown'] })
        return [pscustomobject]@{ Language = $Language; Reply = $unknown; Facts = @() }
    }
    $fact = $found[0]
    $number = [int] "$(Get-LambekExistValue -Fact $fact -Name 'number')"
    $lines = [System.Collections.Generic.List[string]]::new()
    # (the number and the thing as told, where the language has learned no words for it)
    $shape = $(if ($say['Count']) { $say['Count'] } else { '{0} {1}.' })
    $first = $shape -f "$number", "$(Get-LambekExistValue -Fact $fact -Name 'thing')"
    $first = $first.Substring(0, 1).ToUpperInvariant() + $first.Substring(1)
    if ($Check) { return $first }
    $lines.Add($first)
    $lines.Add("- $(Format-LambekFact -Fact $fact -Language $Language -Register 'vous')")
    Set-LambekLastProof -Facts @($fact)
    # (the number, and the sentence it rests on, kept so that when it is taken back it can be said that the number no
    # longer holds)
    Add-LambekDerivation -Item ([pscustomobject]@{ Noun = $Noun }) -Key "exist:$(ConvertTo-LambekNormalizedText -Text $Noun)" -Verdict 'true' -Sentence $first.Trim().TrimEnd('.') `
        -Facts @($fact) -Check @{ Kind = 'exist'; Noun = $Noun; Language = $Language; Said = $first }
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = @() }
}
