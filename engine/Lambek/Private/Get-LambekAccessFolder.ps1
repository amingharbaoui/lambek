function Get-LambekAccessFolder {
    # The folders the user let Lambek work in, for good, each with the day it was given (access.json in the data
    # folder). Lambek works nowhere else on this machine, but in its own data folder (its trash, its logs)
    [CmdletBinding()]
    param()

    if (-not (Test-Path -LiteralPath $script:AccessPath -PathType Leaf)) { return @() }
    try { $saved = Get-Content -LiteralPath $script:AccessPath -Raw | ConvertFrom-Json -AsHashtable }
    catch { throw "The list of folders Lambek may work in cannot be read ($script:AccessPath): $($_.Exception.Message)" }
    return @($saved | Where-Object { $_ -and $_['Path'] } | ForEach-Object { [pscustomobject]@{ Path = [string] $_['Path']; Granted = [string] $_['Granted'] } })
}
