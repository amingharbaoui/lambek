function ConvertTo-LambekExistToken {
    param([string] $Text)

    # The words, plain, without what is between them ("c'e" is "c e", "a-t-il" is "a t il")
    return [string[]] @([regex]::Matches((ConvertTo-LambekNormalizedText -Text $Text), '[\p{L}\p{N}]+') | ForEach-Object { $_.Value })
}
