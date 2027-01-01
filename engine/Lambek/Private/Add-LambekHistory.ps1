function Add-LambekHistory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        [ValidateSet('done')]
        [string] $Outcome = 'done'
    )

    # Nothing is kept from an incognito chat, nor when the user turned it off
    if (-not (Test-LambekKept -What 'Requests')) { return }

    $action = (Get-LambekAction -Id $Step.Action).Action
    $habits = [ordered]@{}
    foreach ($parameter in $action.Parameters) {
        if ($parameter['Habit'] -and $Step.Parameters.Contains($parameter.Name)) { $habits[$parameter.Name] = Format-LambekValue -Value $Step.Parameters[$parameter.Name] }
    }
    $votes = $null
    if ($Step.PSObject.Properties['Votes']) { $votes = $Step.Votes }

    $entry = [ordered]@{ Time = [datetime]::UtcNow.ToString('o'); Action = $Step.Action; Outcome = $Outcome; Votes = $votes; Habits = $habits }
    $folder = Split-Path -Path $script:HistoryPath -Parent
    if ($folder -and -not (Test-Path -LiteralPath $folder)) { New-Item -Path $folder -ItemType Directory -Force | Out-Null }
    Add-Content -LiteralPath $script:HistoryPath -Value ($entry | ConvertTo-Json -Compress -Depth 4)
    (Get-LambekHistory).Add(($entry | ConvertTo-Json -Depth 4 | ConvertFrom-Json -AsHashtable))
}
