function ConvertTo-LambekReason {
    # Why something could not be done, in the language of the answer: what a server, the endpoint or a function of a
    # pack says in English ("There is no service named nginx on this system.") is said as the language file says it
    # ("Il n'y a pas de service nomme nginx sur ce systeme."). What no pattern knows is given as it was said
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    if (-not $Text) { return $Text }
    foreach ($reason in @((Get-LambekLexicon -Language $Language).Reasons | Where-Object { $_ })) {
        $found = [regex]::Match($Text, $reason.Pattern)
        if ($found.Success) { return $found.Result($reason.Say) }
    }
    return $Text
}
