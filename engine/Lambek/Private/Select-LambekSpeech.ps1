function Select-LambekSpeech {
    param([object[]] $Candidates, [string] $Language, [object] $Key, [scriptblock] $Check)

    # The fused measure of the satellites, best first, and the listener asked in that order: the first way it reads
    # right is said. A way the satellites disagree on too much (RAIM: the residuals past the chi-square limit) comes
    # after the others. Not the same frame twice in a row in a conversation when another one is almost as good
    $fusion = Get-LambekSpeechFusion -Language $Language
    $names = Get-LambekSpeechSatellite
    foreach ($candidate in $Candidates) {
        $fused = 0.0
        $sound = $true
        if ($fusion -and $fusion.Names.Count -eq $names.Count) {
            $fused = $fusion.Fuse($candidate.Satellites, $fusion.Weights)
            $sound = $fusion.ChiSquare($candidate.Satellites, $fused) -le $fusion.ChiSquareLimit
        }
        else { $fused = ($candidate.Satellites | Measure-Object -Average).Average }
        $candidate | Add-Member -NotePropertyName Fused -NotePropertyValue $fused -Force
        $candidate | Add-Member -NotePropertyName Sound -NotePropertyValue $sound -Force
    }
    $ranked = @($Candidates | Sort-Object -Stable @{ Expression = { $_.Sound }; Descending = $true }, @{ Expression = { $_.Fused }; Descending = $true }, @{ Expression = { $_.Text } })
    $best = $null
    foreach ($candidate in $ranked) { if (& $Check $candidate) { $best = $candidate; break } }
    if (-not $best) { return $null }
    if ($null -eq $script:SpeechFrames) { $script:SpeechFrames = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance) }
    $last = $null
    if ($script:SpeechFrames.ContainsKey($Key)) { $last = $script:SpeechFrames[$Key] }
    if ($last -and $best.Frame -eq $last) {
        foreach ($candidate in $ranked) {
            if ($candidate.Sound -ne $best.Sound -or $candidate.Fused -lt $best.Fused - 0.1) { continue }
            if ($candidate.Frame -ne $last -and (& $Check $candidate)) { $best = $candidate; break }
        }
    }
    $script:SpeechFrames[$Key] = $best.Frame
    return $best
}
