function Get-LambekCategoryToken {
    param([string] $Text)

    # The words, plain, an elided word on its own: "l'animal" is "l" and "animal"
    return @((ConvertTo-LambekNormalizedText -Text $Text) -split "[\s'\u2019]+" | Where-Object { $_ })
}
