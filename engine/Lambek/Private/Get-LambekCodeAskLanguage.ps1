function Get-LambekCodeAskLanguage {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [System.Collections.Generic.HashSet[string]] $Allowed,
        [System.Collections.Generic.HashSet[string]] $Makes,
        [System.Collections.Generic.HashSet[string]] $These,

        # The words stand before a task of their own: "write" needs no "this"
        [switch] $Lone
    )

    # Paths, quoted names and extensions are no words: ".py" names files, not a language
    $words = @(Get-LambekLanguageToken -Text $Text)
    $language = $null
    $made = $false
    $pointed = $false
    foreach ($word in $words) {
        $known = Resolve-LambekCodeLanguage -Name $word
        if ($known) {
            # Two languages in one message: nothing is guessed
            if ($language -and $language -ne $known.Name) { return $null }
            $language = $known.Name
            continue
        }
        $isKnown = $false
        if ($Makes.Contains($word)) { $made = $true; $isKnown = $true }
        if ($These.Contains($word)) { $pointed = $true; $isKnown = $true }
        if ($Allowed.Contains($word)) { $isKnown = $true }
        # Any other word: the message says more than "give me code"
        if (-not $isKnown) { return $null }
    }
    if (-not $language) { return $null }

    # "write a python script" starts new code; "write it in python" is about the plan
    if ($made -and -not $pointed -and -not $Lone) { return $null }
    return $language
}
