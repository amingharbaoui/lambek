function Invoke-LambekFormLearning {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    # The plan ran: the sentence said before it is now known to mean it, whatever the values
    if (-not $Plan.PSObject.Properties['Rephrased'] -or -not $Plan.Rephrased) { return @() }
    $pair = $Plan.Rephrased
    $forms = Get-LambekFormStore
    if (-not $forms.ContainsKey($pair.Language)) { $forms[$pair.Language] = @{} }
    $forms[$pair.Language][$pair.Key] = [ordered]@{ To = $pair.To; Slots = @($pair.Slots); Action = "$(@($Plan.Steps)[0].Action)" }

    # Kept on disk, sorted, except in an incognito chat
    if (Test-LambekKept -What 'Requests') {
        try {
            $folder = Split-Path -Path $script:FormsPath -Parent
            if ($folder -and -not (Test-Path -LiteralPath $folder)) { New-Item -Path $folder -ItemType Directory -Force | Out-Null }
            $sorted = [ordered]@{}
            foreach ($language in @($forms.Keys | Sort-Object)) {
                $sorted[$language] = [ordered]@{}
                foreach ($key in [string[]] @($forms[$language].Keys | Sort-Object)) { $sorted[$language][$key] = $forms[$language][$key] }
            }
            Set-Content -LiteralPath $script:FormsPath -Value ($sorted | ConvertTo-Json -Depth 5) -Encoding utf8NoBOM
        }
        catch { Write-Warning "The turns of phrase learned could not be written: $($_.Exception.Message)" }
    }
    return @([pscustomobject]@{ Word = $pair.Said; Meaning = $pair.Meaning; Language = $pair.Language })
}
