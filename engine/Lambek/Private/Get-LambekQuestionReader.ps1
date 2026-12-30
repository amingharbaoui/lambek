function Get-LambekQuestionReader {
    # The types and the meanings the words of a language have in questions about the world, learned by
    # tools/Learn-LambekQuestions.ps1 (Data/Knowledge/<language>.questions), read once; nothing when there are none
    param([Parameter(Mandatory)] [string] $Language)

    if ($null -eq $script:QuestionReaders) { $script:QuestionReaders = @{} }
    if (-not $script:QuestionReaders.ContainsKey($Language)) {
        $path = Join-Path $PSScriptRoot "../Data/Knowledge/$Language.questions"
        $script:QuestionReaders[$Language] = $(if (Test-Path -LiteralPath $path -PathType Leaf) { [LambekQuestions]::Load([IO.Path]::GetFullPath($path), $Language) } else { $null })
    }
    return $script:QuestionReaders[$Language]
}
