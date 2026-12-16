function Get-LambekNeitherWord {
    param([string] $Language)

    # The two words that say not of both, learned where English says "neither ... nor" (General.Neither and
    # General.Nor: "ni ... ni", "weder ... noch"); nothing for a language that has none learned
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $general = $(if ($dialogue -and $dialogue['General']) { $dialogue['General'] } else { $null })
    if (-not $general -or -not $general.Contains('Nor')) { return $null }
    $plain = { param($list) @(@($list) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" }) }
    $nor = @(& $plain $general['Nor'])
    if ($nor.Count -eq 0) { return $null }
    $neither = @(if ($general.Contains('Neither')) { & $plain $general['Neither'] })
    return [pscustomobject]@{ Neither = $neither; Nor = $nor }
}
