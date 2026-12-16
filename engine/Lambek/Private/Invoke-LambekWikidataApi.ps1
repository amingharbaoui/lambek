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
