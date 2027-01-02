function Select-LambekReferent {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [string[]] $Tokens = @(),

        [Parameter(Mandatory)]
        [string] $Language
    )

    # The most salient referent that agrees in number with the pronoun ("them" wants several files, "it" one)
    $candidates = @(Get-LambekConversationReferent -Plan $Plan)
    if ($candidates.Count -eq 0) { return $null }
    $singular = @((Get-LambekLexicon -Language $Language).FollowUp['Singular'])
    $number = 'plural'
    if (@($Tokens | Where-Object { $_ -in $singular }).Count -gt 0) {
        $number = 'singular'
        # ("le plus gros", then "supprime-le": the one file the answer named)
        $first = Get-LambekFirstReferent -Plan $Plan
        if ($first) { return $first }
    }
    $agreeing = @($candidates | Where-Object Number -In $number, 'any')
    if ($agreeing.Count -eq 0) { $agreeing = $candidates }
    return @($agreeing | Sort-Object @{ Expression = 'Salience'; Descending = $true } | Select-Object -First 1)[0]
}
