function Test-LambekToldWord {
    # Whether anything told in the chats says this word ("mon cv est sur ma cle USB"): a question about it is then
    # answered from what was told, not from the disk
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $Word,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $base = @(ConvertTo-LambekBaseForm -Tokens @(ConvertTo-LambekNormalizedText -Text $Word) -Language $Language)[0]
    foreach ($fact in @((Get-LambekTold).ToArray()) + @((Get-LambekToldJournal).ToArray())) {
        if (-not $fact.PSObject.Properties['Text']) { continue }
        $said = @([regex]::Matches((ConvertTo-LambekNormalizedText -Text "$($fact.Text)"), '[\p{L}\p{N}]+') | ForEach-Object { $_.Value })
        if ($said.Count -gt 0 -and $base -in @(ConvertTo-LambekBaseForm -Tokens $said -Language $Language)) { return $true }
    }
    return $false
}
