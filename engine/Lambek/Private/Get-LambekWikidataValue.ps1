function Get-LambekWikidataValue {
    # The values of a property of an entity of the API, of its best rank (preferred, else normal; never deprecated),
    # each as Lambek writes facts: an item its id, a date as far as its precision goes, a quantity its number
    param([object] $Entity, [string] $Property)
    if (-not $Entity -or -not $Entity.PSObject.Properties['claims'] -or -not $Entity.claims.PSObject.Properties[$Property]) { return @() }
    $claims = @($Entity.claims.$Property | Where-Object { $_.rank -ne 'deprecated' -and $_.mainsnak.snaktype -eq 'value' })
    if (@($claims | Where-Object rank -EQ 'preferred').Count -gt 0) { $claims = @($claims | Where-Object rank -EQ 'preferred') }
    @(foreach ($claim in $claims) {
            $value = $claim.mainsnak.datavalue.value
            switch ($claim.mainsnak.datavalue.type) {
                'wikibase-entityid' { "$($value.id)" }
                'time' {
                    $m = [regex]::Match("$($value.time)", '^([+-]?\d+)-(\d\d)-(\d\d)')
                    if ($m.Success) {
                        $year = [long]::Parse($m.Groups[1].Value, [cultureinfo]::InvariantCulture)
                        switch ([int] $value.precision) {
                            { $_ -ge 11 } { '{0}-{1}-{2}' -f $year, $m.Groups[2].Value, $m.Groups[3].Value; break }
                            10 { '{0}-{1}' -f $year, $m.Groups[2].Value; break }
                            9 { "$year"; break }
                        }
                    }
                }
                'quantity' { ([decimal]::Parse(("$($value.amount)" -replace '^\+', ''), [cultureinfo]::InvariantCulture)).ToString([cultureinfo]::InvariantCulture) }
                'string' { "$value" }
                'monolingualtext' { "$($value.text)" }
            }
        }) | Where-Object { $_ } | Select-Object -Unique
}
