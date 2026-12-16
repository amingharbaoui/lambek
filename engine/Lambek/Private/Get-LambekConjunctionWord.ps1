function Get-LambekConjunctionWord {
    param([string] $Language)

    # The words that join two things said and say both: learned where English says "and" or "but" (General.And), never
    # those that say one of them; a language that has none learned joins nothing
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $general = $(if ($dialogue -and $dialogue['General']) { $dialogue['General'] } else { $null })
    if (-not $general -or -not $general.Contains('And')) { return }
    @($general['And']) | Where-Object { $_ }
}
