function Add-LambekDrift {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step
    )

    # Kalman on each scorer's bias, from a plan the user ran: the action that ran was the right one
    if (-not (Test-LambekKept -What 'Requests') -or -not $Step.PSObject.Properties['Reading'] -or -not $Step.Reading -or -not $Step.Reading.PSObject.Properties['Rows']) { return }
    $fusion = Get-LambekFusion
    $rows = @($Step.Reading.Rows)
    if (-not $fusion -or $rows.Count -eq 0) { return }
    $fusion.Observe([double[][]] @($rows | ForEach-Object { , [double[]] $_.Values }), [bool[]] @($rows | ForEach-Object { $_.Action -eq $Step.Action }), 0.0001)
    try {
        $folder = Split-Path -Path $script:DriftPath -Parent
        if ($folder -and -not (Test-Path -LiteralPath $folder)) { New-Item -Path $folder -ItemType Directory -Force | Out-Null }
        $data = [ordered]@{ Names = @($fusion.Names); Drift = @($fusion.Drift); DriftVariance = @($fusion.DriftVariance) }
        Set-Content -LiteralPath $script:DriftPath -Value ($data | ConvertTo-Json) -Encoding utf8NoBOM
    }
    catch { Write-Warning "The drift of the scorers could not be written: $($_.Exception.Message)" }
}
