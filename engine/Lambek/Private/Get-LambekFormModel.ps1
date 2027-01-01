function Get-LambekFormModel {
    # The learned forms model of a language (Data/Forms/<language>.forms.gz, with the words of <language>.learned.gz), loaded once; nothing when there is none
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    if ($null -eq $script:FormModels) { $script:FormModels = @{} }
    if ($script:FormModels.ContainsKey($Language)) { return $script:FormModels[$Language] }
    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.forms.gz"
    $model = $null
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        # (with what Lambek learned on its own from plain text, tools/Learn-LambekWords.ps1, and the words of the language
        # as a dictionary says them, tools/Learn-LambekLexicon.ps1, when these were written down)
        $folder = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($path))
        $model = [LambekLoading]::Forms([IO.Path]::GetFullPath($path), (Join-Path $folder "$Language.learned.gz"), (Join-Path $folder "$Language.lexicon.gz"))
    }
    $script:FormModels[$Language] = $model
    # (and the dictionary of the language, once the model is kept: a word it knows is never read as a name only
    # because it is written with a capital)
    if ($model -and -not $model.Dictionary) {
        $dictionary = Get-LambekDictionary -Language $Language
        if ($dictionary) { $model.Dictionary = $dictionary }
    }
    return $model
}
