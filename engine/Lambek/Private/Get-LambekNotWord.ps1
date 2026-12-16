function Get-LambekNotWord {
    param([string] $Language)

    # The word that says not, learned where English says "not" (Dialogue.General.Not); none for a language without it
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $general = $(if ($dialogue -and $dialogue['General']) { $dialogue['General'] } else { $null })
    if (-not $general -or -not $general.Contains('Not')) { return }
    @($general['Not']) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" }
}
