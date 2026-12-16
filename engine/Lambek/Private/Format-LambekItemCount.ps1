function Format-LambekItemCount {
    # "3 files", "1 folder", or "4 items" for both
    param([pscustomobject] $Summary, [object] $Report, [string] $Language)

    $noun = 'item'
    if ($Summary.Folders -eq 0) { $noun = 'file' }
    elseif ($Summary.Files -eq 0) { $noun = 'folder' }
    return Format-LambekPlural -Template $Report.Nouns[$noun] -Language $Language -Values @($Summary.Files + $Summary.Folders)
}
