function ConvertTo-LambekSentence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Template,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Parameters,

        [Parameter(Mandatory)]
        [hashtable] $Units,

        # Names and places between quotes, so the sentence reads back to the same values:
        # none, only those that need it (a space, a name that is not a path or a file), or all
        [ValidateSet('None', 'Needed', 'All')]
        [string] $Quote = 'None',

        # The parameters whose values are words of the pack, never quoted
        [string[]] $Plain = @()
    )

    $parts = [System.Collections.Generic.List[string]]::new()

    foreach ($fragment in $Template) {
        $text = $fragment

        # ?Name: keep only when Name is set, !Name: only when it is not, ?Name=value: only when Name is that value
        $keep = $true
        # (a condition with nothing after it says nothing: "!Count" alone is never written as a word)
        while ($text -match '^(?<sign>[?!])(?<name>[A-Za-z]+)(?:=(?<value>[\w.-]+))?(?: (?<rest>.*))?$') {
            $isSet = $Parameters.Contains($Matches['name'])
            # (a value is named by the pack or as the language says it: "?Kind=File", "?Kind=carpeta")
            if ($isSet -and $Matches['value']) {
                $wanted = $Matches['value']
                $raw = $Parameters[$Matches['name']]
                $isSet = [string] $raw -eq $wanted -or [string] (Format-LambekHumanValue -Name $Matches['name'] -Value $raw -Units $Units) -eq $wanted
            }
            if ($Matches['sign'] -eq '?' -and -not $isSet) { $keep = $false }
            if ($Matches['sign'] -eq '!' -and $isSet) { $keep = $false }
            $text = [string] $Matches['rest']
        }
        if (-not $keep -or -not $text) { continue }

        # {Name} or {Name|lower}
        foreach ($placeholder in [regex]::Matches($text, '\{(?<name>[A-Za-z]+)(?<lower>\|lower)?\}')) {
            $name = $placeholder.Groups['name'].Value
            $value = ''
            if ($Parameters.Contains($name)) {
                $raw = $Parameters[$name]
                if ($Quote -ne 'None' -and $name -notin $Plain) {
                    $all = $Quote -eq 'All'
                    if ($raw -is [array]) { $raw = @($raw | ForEach-Object { Add-LambekQuote -Value $_ -Units $Units -All:$all }) }
                    else { $raw = Add-LambekQuote -Value $raw -Units $Units -All:$all }
                }
                $value = Format-LambekHumanValue -Name $name -Value $raw -Units $Units
            }
            if ($placeholder.Groups['lower'].Success) {
                $value = $value.ToLowerInvariant()
            }
            $text = $text.Replace($placeholder.Value, $value)
        }

        $parts.Add($text)
    }

    return (($parts -join ' ') -replace '\s+', ' ' -replace ' ,', ',').Trim()
}
