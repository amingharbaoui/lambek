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
        $model = [LambekForms]::Load([IO.Path]::GetFullPath($path))
        # What Lambek learned on its own from plain text (tools/Learn-LambekWords.ps1), when it was written down
        $learned = Join-Path $PSScriptRoot "../Data/Forms/$Language.learned.gz"
        if (Test-Path -LiteralPath $learned -PathType Leaf) { $model.AddLearned([LambekSelfReader]::Load([IO.Path]::GetFullPath($learned))) }
        # The words of the language as a dictionary says them (tools/Learn-LambekLexicon.ps1), when there is one
        $lexicon = Join-Path $PSScriptRoot "../Data/Forms/$Language.lexicon.gz"
        if (Test-Path -LiteralPath $lexicon -PathType Leaf) { $model.Lexicon = [LambekLexicon]::Load([IO.Path]::GetFullPath($lexicon)) }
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
        $bare = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $lexicon = Join-Path $PSScriptRoot "../Data/Forms/$Language.lexicon.gz"
        if (Test-Path -LiteralPath $lexicon -PathType Leaf) {
            foreach ($form in [LambekLexicon]::Load([IO.Path]::GetFullPath($lexicon)).Forms.Keys) { [void] $bare.Add([LambekForms]::Bare($form)) }
        }
        # (and the letters of the same words, as written, for a word that tells languages apart only by them: "e" with a grave accent)
        $letters = $null
        $counts = [LambekFormCounts]::Load([IO.Path]::GetFullPath($path), [ref] $letters)
        $known = [pscustomobject]@{ Counts = $counts; Lexicon = $bare; Letters = $letters }
    }
    $script:WrittenWords[$Language] = $known
    return $known
}

function Get-LambekLearnedSmallWord {
    # The small words of a language as its treebanks write them (tools/Learn-LambekSmallWords.ps1,
    # Data/Forms/<language>.small), bare, loaded once; an empty set when there are none
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    if ($null -eq $script:LearnedSmallWords) { $script:LearnedSmallWords = @{} }
    if ($script:LearnedSmallWords.ContainsKey($Language)) { return , $script:LearnedSmallWords[$Language] }
    $words = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.small"
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        foreach ($line in [IO.File]::ReadAllLines([IO.Path]::GetFullPath($path), [Text.Encoding]::UTF8)) {
            if (-not $line -or $line.StartsWith('#')) { continue }
            [void] $words.Add($line.Split("`t")[0])
        }
    }
    $script:LearnedSmallWords[$Language] = $words
    return , $words
}
