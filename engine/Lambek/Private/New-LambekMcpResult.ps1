function New-LambekMcpResult {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an object in memory.')]
    param(
        [string] $ErrorText,
        [string[]] $Output = @()
    )

    [pscustomobject]@{
        Succeeded = -not $ErrorText
        Output    = $Output
        Error     = $ErrorText
        Items     = @($Output)
    }
}
