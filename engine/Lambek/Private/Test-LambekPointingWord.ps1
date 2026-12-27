function Test-LambekPointingWord {
    # Whether a pronoun points at some of the things ("those", "ceux"), and does not stand for all of them ("them",
    # "les"), as the treebanks of its language tag it
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $Word,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $false }
    $tags = @($model.Tags[$Word] | Where-Object { $_ -like 'PRON|*' })
    return $tags.Count -gt 0 -and @($tags | Where-Object { $_ -notmatch '\|PronType=Dem(\||$)' }).Count -eq 0
}
