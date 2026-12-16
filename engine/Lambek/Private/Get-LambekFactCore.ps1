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
