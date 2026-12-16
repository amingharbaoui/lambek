function Get-LambekReplyKind {
    # What a reply is: Empty, NotUnderstood, Abstained, Asked (a question back), or Said (an answer of its own)
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string] $Text,

        [Parameter(Mandatory)]
        [object[]] $Templates
    )

    $plain = ConvertTo-LambekBenchText -Text $Text
    if (-not $plain) { return 'Empty' }
    foreach ($template in $Templates) {
        if ($template.Pattern.IsMatch($plain)) { return $template.Kind }
    }
    return 'Said'
}
