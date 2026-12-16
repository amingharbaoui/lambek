function Select-LambekLanguage {
    param([hashtable] $Belief)

    # The most probable language, English first on a tie
    $best = $null
    foreach ($language in @(Get-LambekAvailableLanguage | Sort-Object { $_ -ne 'en' }, { $_ })) {
        if ($null -eq $best -or $Belief[$language] -gt $Belief[$best] + 1e-12) { $best = $language }
    }
    return $best
}
