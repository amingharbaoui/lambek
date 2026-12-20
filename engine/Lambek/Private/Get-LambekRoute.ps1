function Get-LambekRoute {
    # What a message is, before any reader reads it: one of the acts of Data/acts.json, or nothing when the router
    # abstains. It only proposes: the readers still decide what the message says, and the act changes nothing they read
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [string] $Language
    )

    if (-not $Language) { $Language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) }
    $built = Get-LambekRouter
    $route = $built.Router.Decide([LambekRouter]::Surface($Text, (Get-LambekSmallWord -Language $Language)), $built.Neighbours, $built.Margin, $built.Similarity)
    $act = $null
    if (-not $route.Abstained) { $act = $route.Act }
    # A path, a file or an extension in the message: what it asks is for the readers of the packs
    $files = @([LambekRouter]::Tokens($Text) | Where-Object { $_ -in 'zpath', 'zfile', 'zext' }).Count -gt 0
    return [pscustomobject]@{
        Act        = $act
        Proposed   = $route.Act
        Second     = $route.Second
        Margin     = $route.Margin
        Similarity = $route.Similarity
        Language   = $Language
        Files      = $files
        Neighbours = @($route.Neighbours)
        # The act of the example nearest of all
        Nearest    = $route.Nearest
        # Whether the router hesitates between its two acts (closer than its margin): it then reads no other act sure
        Hesitates  = $route.Margin -lt $built.Margin
    }
}
