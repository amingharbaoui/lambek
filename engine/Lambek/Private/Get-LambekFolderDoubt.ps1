function Get-LambekFolderDoubt {
    # What is still asked about a step that changes things once its folder is given by its server and not by the user
    # ("supprime les fichiers de la planete" on a server with one folder): the clause is read again with that folder, so
    # every check a request with its folder passes is passed here too. Nothing when the step is then ready
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        # The parameter that takes the folder, and the folder
        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(Mandatory)]
        [string] $Folder
    )

    if (-not $Step.PSObject.Properties['Clause'] -or -not "$($Step.Clause)".Trim() -or (Get-LambekAction -Id $Step.Action).Action.Risk -eq 'low') { return }
    $script:GivenFolder = @{ Name = $Name; Value = $Folder }
    try { $card = ConvertTo-LambekRequest -Text $Step.Clause -Language $Step.Language | Resolve-LambekIntent }
    finally { $script:GivenFolder = $null }
    if ($card.Action -ne $Step.Action -or $card.Status -eq 'Ready') { return }
    return [string[]] @($card.Questions)
}
