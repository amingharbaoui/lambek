function Test-LambekWorldOnline {
    # Whether Lambek may ask Wikidata itself what its own slice does not hold: only when the user said yes (the
    # switch of the app's status bar; nothing said is no), never when LAMBEK_OFFLINE is set, nor during a bench
    # (only the answers kept in the bench's frozen cache are read then)
    if ($env:LAMBEK_OFFLINE) { return $false }
    if ($script:WorldCache) { return $false }
    return (Get-LambekSetting -Name 'Online' -Default $false) -eq $true
}

function Get-LambekSetting {
    # A setting of the data folder (settings.json), else its default
    param([string] $Name, [object] $Default)
    if (-not (Test-Path -LiteralPath $script:SettingsPath -PathType Leaf)) { return $Default }
    try { $settings = Get-Content -LiteralPath $script:SettingsPath -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable }
    catch { return $Default }
    if ($settings -is [hashtable] -and $settings.ContainsKey($Name)) { return $settings[$Name] }
    return $Default
}

function Save-LambekSetting {
    # Written beside the others, the file kept whole
    param([string] $Name, [object] $Value)
    $settings = @{}
    if (Test-Path -LiteralPath $script:SettingsPath -PathType Leaf) {
        try { $settings = Get-Content -LiteralPath $script:SettingsPath -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable } catch { $settings = @{} }
        if ($settings -isnot [hashtable]) { $settings = @{} }
    }
    $settings[$Name] = $Value
    New-Item -ItemType Directory -Path (Split-Path -Path $script:SettingsPath -Parent) -Force | Out-Null
    [IO.File]::WriteAllText($script:SettingsPath, (ConvertTo-Json -InputObject $settings -Depth 5), [Text.UTF8Encoding]::new($false))
}

function Invoke-LambekWikidataApi {
    # One question to the Wikidata API (action, ids or a name to look for, never a sentence), its answer kept with the
    # day it was asked. A bench reads its frozen cache only; else an answer younger than thirty days is read again, an
    # older one asked anew when Lambek may ask (kept as it was when it may not, or when Wikidata does not answer)
    param([System.Collections.Specialized.OrderedDictionary] $Query)

    $pairs = @(foreach ($key in $Query.Keys) { "$key=$([uri]::EscapeDataString([string] $Query[$key]))" })
    $text = $pairs -join '&'
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text))).Substring(0, 24).ToLowerInvariant()
    $folder = $(if ($script:WorldCache) { $script:WorldCache } else { $script:WorldOnlinePath })
    $file = Join-Path $folder "$hash.json"
    $kept = $null
    if (Test-Path -LiteralPath $file -PathType Leaf) {
        try { $kept = Get-Content -LiteralPath $file -Raw -Encoding utf8 | ConvertFrom-Json } catch { $kept = $null }
    }
    if ($kept -and ($script:WorldCache -or ([datetime]::UtcNow - [datetime]::ParseExact($kept.Day, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture)).TotalDays -lt 30)) { return $kept }
    if (-not (Test-LambekWorldOnline)) { return $kept }
    try {
        $version = "$((Get-Module Lambek).Version)"
        if (-not $version) { $version = '0' }
        $answer = Invoke-RestMethod -Uri "https://www.wikidata.org/w/api.php?$text&format=json&formatversion=2" -TimeoutSec 8 `
            -Headers @{ 'User-Agent' = "Lambek/$version (a desktop assistant that reads Wikidata)" }
    }
    catch {
        Write-Verbose "Wikidata did not answer: $($_.Exception.Message)"
        return $kept
    }
    if ($answer.PSObject.Properties['error']) { return $kept }
    $record = [pscustomobject]@{ Day = [datetime]::UtcNow.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture); Query = $text; Answer = $answer }
    try {
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        [IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject $record -Depth 30 -Compress), [Text.UTF8Encoding]::new($false))
    }
    catch { Write-Verbose "The answer of Wikidata could not be kept: $($_.Exception.Message)" }
    return ($record | ConvertTo-Json -Depth 30 | ConvertFrom-Json)
}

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

function Get-LambekWikidataLabel {
    # The names of entities in a language, else in the one of every language, English, French
    param([object[]] $Entities, [string] $Language)
    $names = @{}
    foreach ($entity in $Entities) {
        if (-not $entity.PSObject.Properties['labels']) { continue }
        foreach ($code in @($Language, 'mul', 'en', 'fr')) {
            if ($entity.labels.PSObject.Properties[$code]) { $names[$entity.id] = $entity.labels.$code.value; break }
        }
    }
    return $names
}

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
