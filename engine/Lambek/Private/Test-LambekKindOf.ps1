function Test-LambekKindOf {
    # True when a meaning is, a few steps up its hypernyms, a meaning the English word names
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [object] $Dictionary,

        [Parameter(Mandatory)]
        [string] $Synset,

        [Parameter(Mandatory)]
        [string] $Word
    )

    $level = @($Synset)
    for ($step = 0; $step -lt 6 -and $level.Count -gt 0; $step++) {
        $next = @(foreach ($item in $level) {
                foreach ($link in $Dictionary.Links($item)) { if ($link -like 'hyper:*') { $link.Substring(6) } }
            })
        foreach ($item in $next) { if (@($Dictionary.Written($item, 'en')) -contains $Word) { return $true } }
        $level = $next
    }
    return $false
}
