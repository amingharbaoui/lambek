function Test-LambekLanguageSignal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    # True when the words point to one language more than to the others
    $words = @((ConvertTo-LambekNormalizedText -Text $Text) -split '[^\p{L}\p{N}]+' | Where-Object { $_ })
    $scores = Get-LambekLanguageScore -Tokens $words
    $best = ($scores.Values | Measure-Object -Maximum).Maximum
    return $best -gt 0 -and @($scores.Values | Where-Object { $_ -eq $best }).Count -eq 1
}
