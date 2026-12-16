function Get-LambekWorldOnline {
    <#
    .SYNOPSIS
        A fact Lambek's slice of Wikidata does not hold, asked to Wikidata: the property of a thing it knows (its id
        only is sent), or of a thing it does not know, looked for by its name (the name only, never the question).
        Nothing when the name names several things none of which is clearly the best known, or when Wikidata cannot be
        asked: nothing is said rather than something unsure.
    #>
    param(
        [string] $Id,
        [string] $Name,
        [Parameter(Mandatory)]
        [string] $Property,
        [Parameter(Mandatory)]
        [string] $Language
    )

    $code = $(if ($Language -eq 'pt-br') { 'pt' } else { $Language })
    $languages = (@($code, 'mul', 'en', 'fr') | Select-Object -Unique) -join '|'
    $thing = $null
    if ($Id) {
        $answer = Invoke-LambekWikidataApi -Query ([ordered]@{ action = 'wbgetentities'; ids = $Id; props = 'labels|claims'; languages = $languages })
        if (-not $answer) { return $null }
        $thing = @($answer.Answer.entities.PSObject.Properties | ForEach-Object Value | Where-Object { $_.id -eq $Id }) | Select-Object -First 1
    }
    elseif ($Name) {
        # (the things whose name or other name is the name said, as Wikidata finds them in the language)
        $found = Invoke-LambekWikidataApi -Query ([ordered]@{ action = 'wbsearchentities'; search = $Name; language = $code; uselang = $code; type = 'item'; limit = '7' })
        if (-not $found) { return $null }
        $plain = [LambekFacts]::Plain($Name)
        $ids = @($found.Answer.search | Where-Object { [LambekFacts]::Plain("$($_.match.text)") -ceq $plain } | ForEach-Object id | Select-Object -Unique)
        if ($ids.Count -eq 0) { return $null }
        $answer = Invoke-LambekWikidataApi -Query ([ordered]@{ action = 'wbgetentities'; ids = ($ids -join '|'); props = 'labels|claims|sitelinks'; languages = $languages })
        if (-not $answer) { return $null }
        # (of those that have the property, the one most Wikipedias write about, by more than twice the next)
        $having = @($answer.Answer.entities.PSObject.Properties | ForEach-Object Value | Where-Object { @(Get-LambekWikidataValue -Entity $_ -Property $Property).Count -gt 0 } |
                Sort-Object { @($_.sitelinks.PSObject.Properties).Count } -Descending)
        if ($having.Count -eq 0) { return $null }
        if ($having.Count -gt 1 -and @($having[1].sitelinks.PSObject.Properties).Count * 2 -gt @($having[0].sitelinks.PSObject.Properties).Count) { return $null }
        $thing = $having[0]
    }
    if (-not $thing) { return $null }

    $values = @(Get-LambekWikidataValue -Entity $thing -Property $Property)
    if ($values.Count -eq 0) { return $null }
    $items = @($values | Where-Object { $_ -match '^Q\d+$' })
    $names = @{}
    if ($items.Count -gt 0) {
        $labels = Invoke-LambekWikidataApi -Query ([ordered]@{ action = 'wbgetentities'; ids = ($items -join '|'); props = 'labels'; languages = $languages })
        if ($labels) { $names = Get-LambekWikidataLabel -Entities @($labels.Answer.entities.PSObject.Properties | ForEach-Object Value) -Language $code }
    }
    # (a thing with no name in any language Lambek reads is not said as its id)
    $said = @(foreach ($value in $values) { if ($value -match '^Q\d+$') { if ($names.ContainsKey($value)) { $names[$value] } } else { $value } })
    if ($said.Count -ne $values.Count) { return $null }
    $thingNames = Get-LambekWikidataLabel -Entities @($thing) -Language $code
    [pscustomobject]@{
        Id     = $thing.id
        Label  = $(if ($thingNames.ContainsKey($thing.id)) { $thingNames[$thing.id] } else { $Name })
        Values = $said
        Ids    = $values
        Day    = $answer.Day
    }
}
