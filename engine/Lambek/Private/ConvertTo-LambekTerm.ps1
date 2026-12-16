function ConvertTo-LambekTerm {
    param([AllowNull()] [object] $Value)

    # A value as a constant of the logic: plain letters, so "Lyon" told and "lyon" asked are the same thing
    $text = ConvertTo-LambekNormalizedText -Text (Format-LambekValue -Value $Value)
    return '"' + "$text".Trim().Replace('"', '""') + '"'
}
