function Get-LambekSignalName {
    # The satellites: two structural (grammar, meaning on the reduction), four on the words
    return [string[]] @('Grammar', 'Structure', 'Cosine', 'WordJaccard', 'NGramJaccard', 'Edit')
}
