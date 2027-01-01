function ConvertTo-LambekNormalizedText {
    # A text as words are compared (Native/Loading.cs): no accents, small letters, one space between words, an apostrophe
    # read as a space; a pronoun joined to its verb stands alone ("deplace-les" is "deplace les")
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    return [LambekPlainText]::Of($Text)
}
