function Get-LambekDoubt {
    <#
    .SYNOPSIS
        Finds the words that leave a request unsure ("peut-etre", "maybe", "tal vez"), and the request said without them.
    .DESCRIPTION
        A change is never made on an unsure request: the caller asks first. The words come from the Doubts list of every
        language file. The text is compared without accents and case, but the word and the request given back are those
        the person typed, so a choice can show and send exactly that.
    .EXAMPLE
        Get-LambekDoubt -Text 'supprime peut-etre les fichiers .log dans C:\Logs' -Language fr
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $words = @((Get-LambekLexicon -Language $Language).Doubts | Where-Object { $_ })
    if ($words.Count -eq 0) { return $null }

    # One letter for each letter typed, without its accent and in lower case, so a place found here is the same place
    # in what was typed ("PEUT-ETRE" is "peut-etre")
    $plain = [System.Text.StringBuilder]::new($Text.Length)
    foreach ($character in $Text.ToCharArray()) {
        # (half of a character drawn in two, an emoji, stays as it is: alone it has no accent to take off)
        if ([char]::IsSurrogate($character)) { [void] $plain.Append($character); continue }
        $base = ([string] $character).Normalize([System.Text.NormalizationForm]::FormD)[0]
        [void] $plain.Append([char]::ToLowerInvariant($base))
    }
    $plain = $plain.ToString()

    # The longest first ("a lo mejor" before a shorter word); a space or a dash between two parts may be either, or
    # missing ("peut etre", "peutetre" are typed too)
    $parts = @($words | Sort-Object -Property Length -Descending | ForEach-Object {
            ((ConvertTo-LambekNormalizedText -Text $_) -split '[\s-]+' | ForEach-Object { [regex]::Escape($_) }) -join '[\s-]?'
        })
    $pattern = [regex]::new("(?<![\p{L}\p{N}])(?:$($parts -join '|'))(?![\p{L}\p{N}])")
    $found = @($pattern.Matches($plain))
    if ($found.Count -eq 0) { return $null }

    # The request without them: a comma that only set the word apart goes with it ("delete them, maybe")
    $without = $Text
    foreach ($match in @($found | Sort-Object -Property Index -Descending)) {
        $left = $without.Substring(0, $match.Index).TrimEnd()
        $right = $without.Substring($match.Index + $match.Length).TrimStart()
        if ($left.EndsWith(',')) { $left = $left.Substring(0, $left.Length - 1).TrimEnd() }
        elseif ($right.StartsWith(',')) { $right = $right.Substring(1).TrimStart() }
        $without = (@($left, $right) | Where-Object { $_ }) -join ' '
    }

    [pscustomobject]@{
        Word    = $Text.Substring($found[0].Index, $found[0].Length)
        Without = $without.Trim()
    }
}
