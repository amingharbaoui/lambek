function Test-LambekCodeEscape {
    param([System.Text.Rune] $Rune)

    # Control characters, invisible format characters (the ones that reorder text) and characters with no meaning
    $category = [System.Text.Rune]::GetUnicodeCategory($Rune)
    return $category -in @(
        [System.Globalization.UnicodeCategory]::Control
        [System.Globalization.UnicodeCategory]::Format
        [System.Globalization.UnicodeCategory]::LineSeparator
        [System.Globalization.UnicodeCategory]::ParagraphSeparator
        [System.Globalization.UnicodeCategory]::PrivateUse
        [System.Globalization.UnicodeCategory]::OtherNotAssigned
    )
}
