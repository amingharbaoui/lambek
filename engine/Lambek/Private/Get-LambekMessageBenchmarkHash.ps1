function Get-LambekMessageBenchmarkHash {
    # The hash of the cases of a split, as written: the test split is frozen, and this says whether it changed
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]] $Cases
    )

    $text = ConvertTo-Json -InputObject @($Cases) -Depth 20 -Compress
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text))).ToLowerInvariant()
}
