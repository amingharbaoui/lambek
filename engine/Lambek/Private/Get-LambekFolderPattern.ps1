function Get-LambekFolderPattern {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    # Every known folder name as one regex, longest first, with or without accents
    return ConvertTo-LambekWordPattern -Names @((Get-LambekKnownFolder).Keys)
}
