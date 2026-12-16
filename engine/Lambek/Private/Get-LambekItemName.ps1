function Get-LambekItemName {
    # How an item is named in what a step affects: a file by its path, anything else by its name (and its id)
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [object] $Item
    )

    if (Test-LambekFileItem -Item $Item) { return [string] $Item.FullName }
    $name = $(if ($Item.PSObject.Properties['Name']) { [string] $Item.Name } else { [string] $Item })
    if ($Item.PSObject.Properties['Id']) { $name = "$name ($($Item.Id))" }
    return $name
}
