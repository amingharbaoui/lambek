function Get-LambekSpeechData {
    param([string] $Language)

    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    if (-not $dialogue -or -not $dialogue['Speech']) { return $null }
    return $dialogue['Speech']
}
