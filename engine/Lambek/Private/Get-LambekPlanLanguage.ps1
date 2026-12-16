function Get-LambekPlanLanguage {
    # The language a plan was asked in: that of its first step (English for a plan without steps)
    [CmdletBinding()]
    [OutputType([string])]
    param([object] $Plan)

    if ($Plan -and @($Plan.Steps).Count -gt 0 -and $Plan.Steps[0].Language) { return [string] $Plan.Steps[0].Language }
    return 'en'
}
