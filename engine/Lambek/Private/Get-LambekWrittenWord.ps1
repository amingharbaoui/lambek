function Get-LambekWrittenWord {
    # How often the treebanks of a language wrote each word, bare, and the words its lexicon holds, bare (what a word
    # says of the language a message is in), loaded once without the tagger; nothing when there is no forms model
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    if ($null -eq $script:WrittenWords) { $script:WrittenWords = @{} }
    if ($script:WrittenWords.ContainsKey($Language)) { return $script:WrittenWords[$Language] }
    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.forms.gz"
    $known = $null
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        # (and the letters of the same words, as written, for a word that tells languages apart only by them: "e" with a grave accent)
        $folder = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($path))
        $known = [LambekLoading]::Written([IO.Path]::GetFullPath($path), (Join-Path $folder "$Language.lexicon.gz"))
    }
    $script:WrittenWords[$Language] = $known
    return $known
}
