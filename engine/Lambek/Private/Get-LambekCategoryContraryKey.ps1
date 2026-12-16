function Get-LambekCategoryContraryKey {
    param([string] $Atom)

    # The word an atom is, as the contraries learned are written: itself, or the one word kept whole when it was read
    # as no adjective ("op:rapido": "rapido" read as an adverb in "Rex es rapido")
    if ($Atom -match '^op:(\p{L}+)$') { return $Matches[1] }
    return $Atom
}
