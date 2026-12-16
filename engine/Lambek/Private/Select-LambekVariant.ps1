function Select-LambekVariant {
    param([string] $Key, [string[]] $Variants)

    # Variety without chance: the first phrasing the first time, then a stable hash picks one not said in the last two turns
    if ($Variants.Count -le 1) { return $Variants[0] }
    if (-not $script:SpeechRecent.ContainsKey($Key)) { $script:SpeechRecent[$Key] = [System.Collections.Generic.List[int]]::new() }
    $recent = $script:SpeechRecent[$Key]
    $index = 0
    if ($recent.Count -gt 0) { $index = [LambekSpeech]::Pick("$Key|$($script:SpeechTurn)", $Variants.Count, [int[]] @($recent | Select-Object -Last 2)) }
    $recent.Add($index)
    if ($recent.Count -gt 8) { $recent.RemoveAt(0) }
    $script:SpeechTurn++
    return $Variants[$index]
}
