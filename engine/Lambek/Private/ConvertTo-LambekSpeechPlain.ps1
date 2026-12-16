function ConvertTo-LambekSpeechPlain {
    param([string] $Text)

    # As a sentence is read: a comma only marks a pause
    return ((("$Text".Trim().TrimEnd('.')) -replace ',', ' ') -replace '\s+', ' ').Trim()
}
