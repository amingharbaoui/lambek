function Get-LambekTakenBackText {
    param([string] $Text, [string] $Language)

    # What follows the words that take back what was told, when the sentence opens with them ("non, ma soeur habite a
    # Paris", "actually, my sister lives in Paris"): the words of each language for it, marked off by a comma or a colon,
    # or those it says where English says "actually" (Get-LambekCategoryVocabulary). Nothing when it does not open so
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    if (-not $data) { return $null }
    $escape = { param($words) @($words | Where-Object { $_ } | Sort-Object { -"$_".Length }, { "$_" } | ForEach-Object { [regex]::Escape("$_") -replace '\\ ', '\s+' }) }
    $taking = @(& $escape $data['Corrections'])
    $opening = @(& $escape $data['Actually'])
    $plain = "$Text".Trim()
    $taken = $null
    if ($taking.Count -gt 0) {
        $match = [regex]::Match($plain, "(?i)^(?:(?:$($taking -join '|'))\s*[,:]\s*)+(?:(?:$($taking -join '|'))\s+)?")
        if ($match.Success -and $match.Length -lt $plain.Length) { $taken = $plain.Substring($match.Length) }
    }
    if (-not $taken -and $opening.Count -gt 0) {
        $match = [regex]::Match($plain, "(?i)^(?:$($opening -join '|'))(?:\s*[,:]\s*|\s+)")
        if ($match.Success -and $match.Length -lt $plain.Length) { $taken = $plain.Substring($match.Length) }
    }
    if (-not $taken) { return $null }
    return $taken.Substring(0, 1).ToUpperInvariant() + $taken.Substring(1)
}
