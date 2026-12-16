function Find-LambekSuggestion {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    # A request the user confirmed first, then an example of a pack in any language (a typo can hide the language):
    # close in letters, or holding most of the words of the request
    $sources = @(Get-LambekMemoryStore) + @(Get-LambekAvailableLanguage | ForEach-Object { Get-LambekExampleMemory -Language $_ })
    foreach ($memory in $sources) {
        $found = @(Find-LambekMemory -Text $Text -Language $Language -First 3 -Memory $memory | Where-Object { $_.Text -ne $Text })
        $close = $found | Where-Object { $_.Shape -ge 0.45 -or ($_.Shared -ge 2 -and $_.Coverage -ge 0.6) } | Select-Object -First 1
        if ($close) { return $close }
    }
    return $null
}
