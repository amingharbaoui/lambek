function Get-LambekExceptionParameter {
    # The parameters of an action that say what it leaves out ("except the .log files"): those read after a word that
    # leaves something out in the language of the request
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $ActionId,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $leaves = @((Get-LambekLexicon -Language $Language).Exclusions)
    @((Get-LambekAction -Id $ActionId).Action.Parameters | Where-Object { $_.ContainsKey('After') -and @($_.After | Where-Object { $_ -in $leaves }).Count -gt 0 })
}
