function New-LambekMcpViolation {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an object in memory.')]
    param([string] $Text)

    [pscustomobject]@{ Rule = 'Schema'; Line = 0; Text = $Text }
}
