function Get-LambekVerdict {
    [OutputType([string])]
    param([bool] $For, [bool] $Against)

    # What an answer is, in the four values of Belnap, from whether something told says so and whether something told
    # says not: true, false, both (what was told contradicts itself there), none (it is not known). One definition for
    # every part that answers (LambekVerdict, as the board uses it)
    return [LambekVerdict]::Of($For, $Against)
}
