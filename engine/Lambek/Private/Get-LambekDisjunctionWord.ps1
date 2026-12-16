function Get-LambekDisjunctionWord {
    param([string] $Language)

    # The words that join two things said and say one of them: learned where English says "or" (General.Or); a
    # language that has none learned joins nothing so
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $general = $(if ($dialogue -and $dialogue['General']) { $dialogue['General'] } else { $null })
    if (-not $general -or -not $general.Contains('Or')) { return }
    @($general['Or']) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" }
}
