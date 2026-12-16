function Get-LambekFusion {
    # Read once from the data folder of the module; the user's own drift (Kalman) is kept apart, in the data folder
    if ($null -ne $script:Fusion) { return $script:Fusion }
    $path = Join-Path $PSScriptRoot '../Data/fusion.json'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $fusion = [LambekFusion]::Load((Get-Content -LiteralPath $path -Raw))
    if (Test-Path -LiteralPath $script:DriftPath -PathType Leaf) {
        try {
            $drift = Get-Content -LiteralPath $script:DriftPath -Raw | ConvertFrom-Json
            if ((@($drift.Names) -join ',') -eq (@($fusion.Names) -join ',')) {
                $fusion.Drift = [double[]] @($drift.Drift)
                $fusion.DriftVariance = [double[]] @($drift.DriftVariance)
            }
        }
        catch { Write-Verbose "The drift of the scorers could not be read: $($_.Exception.Message)" }
    }
    $script:Fusion = $fusion
    return $fusion
}
