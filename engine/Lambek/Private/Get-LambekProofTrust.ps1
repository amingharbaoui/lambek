function Get-LambekProofTrust {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # What an answer rests on, as Get-LambekProofSource gives it
        [AllowEmptyCollection()]
        [object[]] $Sources = @()
    )

    # A chain of proof is as sure as its weakest link (the minimum, the t-norm of Godel): a deduction adds no doubt of
    # its own, the checker works it out again, so what can be wrong is only what it rests on. The weakest link is the
    # least sure source; between two as sure, the one checked the fewest times. Each source counts once, whatever number
    # of things it gave
    $weakest = $null
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($source in @($Sources | Where-Object { $_ })) {
        $trust = Get-LambekSourceTrust -Source $source
        if ($trust.Given -or -not $seen.Add("$($trust.Kind)|$($trust.Name)")) { continue }
        if (-not $weakest -or $trust.Trust -lt $weakest.Trust -or ($trust.Trust -eq $weakest.Trust -and $trust.Checked -lt $weakest.Checked)) { $weakest = $trust }
    }
    [pscustomobject]@{
        # Nothing but what was told, worked out or supposed in so many words: as sure as the reasoning
        Given   = $null -eq $weakest
        Trust   = $(if ($weakest) { $weakest.Trust } else { 1.0 })
        Weakest = $weakest
    }
}
