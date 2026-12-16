function Get-LambekCategoryAtomPart {
    param([string] $Atom)

    # The properties a property is made of: itself, or each of several kinds one is one of ("or:chat;chien")
    if ($Atom.StartsWith('or:')) { return @($Atom.Substring(3) -split '[;&]' | Where-Object { $_ }) }
    return @($Atom)
}
