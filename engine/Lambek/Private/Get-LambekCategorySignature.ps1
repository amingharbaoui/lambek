function Get-LambekCategorySignature {
    param([pscustomobject] $Item)

    # What a sentence says, the same whatever words said it: to see that a sentence said back reads the same.
    # A rule told with "si" says both its parts ("if|is~name:rex~chien|does~name:rex~v:aboyer"), and so does one of two
    # things told with "ou" ("or|is~name:rex~chien|is~name:max~chat"); what someone believes
    # says who, and what is believed ("believe|name:alice|is~name:rex~chat")
    $part = { param($i) "$((Get-LambekCategorySignature -Item $i) -replace '\|', '~')" }
    if ($Item.Kind -eq 'if') { return "if|$(& $part $Item.If)|$(& $part $Item.Then)" }
    if ($Item.Kind -eq 'or') { return "or|$(& $part $Item.Either[0])|$(& $part $Item.Either[1])" }
    if ($Item.Kind -in 'believe', 'notbelieve', 'askbelieve') { return "$($Item.Kind)|$($Item.Holder.Individual.Key)|$(& $part $Item.Content)" }
    $who = ''
    if ($Item.Individual) { $who = $Item.Individual.Key }
    elseif ($Item.Subject) { $who = ($Item.Subject.Atoms -join '+') }
    $usual = $(if ($Item.PSObject.Properties['Default'] -and $Item.Default) { 'usual:' } else { '' })
    return "$usual$($Item.Kind)|$who|$($Item.Predicate.Atoms -join '+')"
}
