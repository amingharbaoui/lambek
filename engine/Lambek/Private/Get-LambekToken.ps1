function Get-LambekToken {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return [pscustomobject]@{ Tokens = [string[]] @(); Tokenizer = 'None'; Joined = [string[]] @() }
    }

    # PowerShell parser
    $tokens = $null
    $errors = $null
    [void] [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref] $tokens, [ref] $errors)

    if ($errors.Count -eq 0) {
        $words = [System.Collections.Generic.List[string]]::new()
        $joined = [System.Collections.Generic.List[string]]::new()

        # Every token made only of letters, digits, or _: words, numbers, and keywords like "in" or "for"
        foreach ($token in $tokens) {
            if ($token.Text -match '^[\p{L}\p{N}_]+$') {
                $words.Add($token.Text)
            }
            # A word with the punctuation that ends a sentence glued to it ("why?", "ok!"), or the one that opens a
            # question or an exclamation in Spanish before it (U+00BF, U+00A1)
            elseif ($token.Text -match '^[\u00bf\u00a1]*(?<word>[\p{L}\p{N}_]+)[?!.,;:]*$') {
                $words.Add($Matches['word'])
            }
            # Words joined by hyphens ("read-only", "alleen-lezen", "est-il") are not read, but kept aside: an order
            # must not be done as if they were not said ("delete read-only files" is not "delete files")
            elseif ($token.Text -match '^[\u00bf\u00a1]*(?<word>[\p{L}\p{N}_]+(?:-[\p{L}\p{N}_]+)+)[?!.,;:]*$') {
                $joined.Add($Matches['word'])
            }
            # (nor words joined by any other sign, "images+videos")
            elseif ($token.Text -match '\p{L}' -and $token.Text -match '^(?<word>[\p{L}\p{N}_]+(?:[/+&|*=#~][\p{L}\p{N}_]+)+)[?!.,;:]*$') {
                $joined.Add($Matches['word'])
            }
        }

        return [pscustomobject]@{ Tokens = $words.ToArray(); Tokenizer = 'PowerShellParser'; Joined = $joined.ToArray() }
    }

    # Fallback
    $fallback = [System.Collections.Generic.List[string]]::new()
    foreach ($match in [regex]::Matches($Text, '[\p{L}\p{N}_]+')) {
        $fallback.Add($match.Value)
    }

    return [pscustomobject]@{ Tokens = $fallback.ToArray(); Tokenizer = 'RegexFallback'; Joined = [string[]] @() }
}
