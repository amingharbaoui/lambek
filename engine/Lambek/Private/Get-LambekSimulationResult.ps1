function Get-LambekSimulationResult {
    # What a simulation says, here or on servers: its steps, the state they found, whether a yes is asked, and for
    # what cannot be undone the code to type
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Results,

        [Parameter(Mandatory)]
        [string] $Status,

        [Parameter(Mandatory)]
        [string] $StateHash,

        [bool] $Adds = $false,

        # On servers: what each of them said
        [object[]] $Servers
    )

    # What cannot be undone: a high-risk step that changes something and whose action does not keep it (a deletion
    # without Permanent goes to Lambek's trash), or a high-risk call to a tool. Only then is a code typed: the number
    # of items that would go for good, so typing it says they were counted; a call that names no items keeps a code
    $final = @($results | Where-Object {
            $_.Risk -eq 'high' -and ($_.Count -gt 0 -or $Plan.Steps[$_.Step - 1].Output -eq 'mcp') -and -not (Test-LambekReversible -Step $Plan.Steps[$_.Step - 1])
        })
    $confirmationCode = $null
    if ($final.Count -gt 0) {
        $lost = ($final | Measure-Object -Property Count -Sum).Sum
        $confirmationCode = $(if ($lost -gt 0) { [string] $lost } else { $Plan.PlanHash.Substring(0, 6).ToUpperInvariant() })
    }

    return [pscustomobject]@{
        PSTypeName       = 'Lambek.Simulation'
        Status           = $status
        Risk             = $Plan.Risk
        PlanHash         = $Plan.PlanHash
        StateHash        = $stateHash
        ConfirmationCode = $confirmationCode
        Final            = $final.Count -gt 0
        Asks             = $Plan.Risk -ne 'low' -and -not ($Plan.Risk -eq 'medium' -and $adds)
        Steps            = @($results)
        Servers          = @($Servers | Where-Object { $null -ne $_ })
    }
}
