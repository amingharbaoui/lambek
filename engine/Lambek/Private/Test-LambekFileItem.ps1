function Test-LambekFileItem {
    # True for a file or a folder; false for what a step of the system pack gives (a service, a process, a disk)
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [object] $Item
    )

    return [bool] $Item.PSObject.Properties['FullName']
}
