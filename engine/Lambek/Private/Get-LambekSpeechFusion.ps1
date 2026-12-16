function Get-LambekSpeechFusion {
    param([string] $Language)

    # The fusion of the satellites fitted by Optimize-LambekSpeech; none fitted, they weigh the same
    if ($null -eq $script:SpeechFusion) { $script:SpeechFusion = @{} }
    if (-not $script:SpeechFusion.ContainsKey($Language)) {
        $path = Join-Path $PSScriptRoot "../Data/Speech/$Language.speech.json"
        $fusion = $null
        if (Test-Path -LiteralPath $path -PathType Leaf) { $fusion = [LambekFusion]::Load((Get-Content -LiteralPath $path -Raw)) }
        $script:SpeechFusion[$Language] = $fusion
    }
    return $script:SpeechFusion[$Language]
}
