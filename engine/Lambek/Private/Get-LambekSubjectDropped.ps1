function Get-LambekSubjectDropped {
    param([string] $Language)

    # Whether a language leaves out the one a sentence is about ("ladra", "abbaia"), learned from its treebanks
    # (tools/Learn-LambekSubject.ps1, Data/Forms/<language>.subject): at least one main clause in twenty with a
    # conjugated verb and no subject. The languages that write it nearly always leave it out at most one in fifty
    # (French one in a thousand), those that leave it out more than one in ten
    if ($null -eq $script:LearnedSubject) { $script:LearnedSubject = @{} }
    if (-not $script:LearnedSubject.ContainsKey($Language)) {
        $dropped = $false
        $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.subject"
        if (Test-Path -LiteralPath $path) {
            foreach ($line in [IO.File]::ReadAllLines($path)) {
                $cells = $line.Split("`t")
                if ($cells.Count -eq 3 -and $cells[0] -eq 'dropped' -and [int] $cells[2] -gt 0) { $dropped = ([int] $cells[1]) * 20 -ge [int] $cells[2] }
            }
        }
        $script:LearnedSubject[$Language] = $dropped
    }
    return $script:LearnedSubject[$Language]
}
