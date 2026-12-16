function ConvertTo-LambekCodeLiteral {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Value,

        [Parameter(Mandatory)]
        [ValidateSet('PowerShell', 'Python', 'JavaScript', 'CSharp', 'Rust', 'Bash')]
        [string] $Language
    )

    # A text that could not be written back safely is refused before any code is made
    $problem = Test-LambekCodeText -Value $Value
    if ($problem) {
        throw "This text cannot be written in code: $problem."
    }

    # Bash: single quotes keep every character as it is, only the single quote itself is closed and opened again
    if ($Language -eq 'Bash') {
        return "'" + $Value.Replace("'", "'\''") + "'"
    }

    # PowerShell: single quotes when no character needs an escape (the usual case), else double quotes
    if ($Language -eq 'PowerShell') {
        $plain = $true
        foreach ($rune in $Value.EnumerateRunes()) {
            if (Test-LambekCodeEscape -Rune $rune) { $plain = $false }
        }
        if ($plain) {
            return "'" + [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($Value) + "'"
        }
    }

    # The other languages (and PowerShell with control characters): double quotes with escapes
    $builder = [System.Text.StringBuilder]::new()
    [void] $builder.Append('"')
    foreach ($rune in $Value.EnumerateRunes()) {
        $text = $rune.ToString()
        $code = $rune.Value

        if (Test-LambekCodeEscape -Rune $rune) {
            # A control or invisible character is written by its number
            if ($Language -eq 'PowerShell') { [void] $builder.Append('`u{' + $code.ToString('X') + '}') }
            elseif ($Language -eq 'Python' -and $code -le 0xFFFF) { [void] $builder.Append('\u' + $code.ToString('x4')) }
            elseif ($Language -eq 'Python') { [void] $builder.Append('\U' + $code.ToString('x8')) }
            elseif ($Language -eq 'CSharp' -and $code -le 0xFFFF) { [void] $builder.Append('\u' + $code.ToString('x4')) }
            elseif ($Language -eq 'CSharp') { [void] $builder.Append('\U' + $code.ToString('x8')) }
            else { [void] $builder.Append('\u{' + $code.ToString('x') + '}') }
        }
        elseif ($Language -eq 'PowerShell') {
            # Inside double quotes PowerShell reads the backtick, the dollar and every kind of double quote
            if ($text -eq '`' -or $text -eq '$' -or $code -in 0x22, 0x201C, 0x201D, 0x201E) { [void] $builder.Append('`') }
            [void] $builder.Append($text)
        }
        else {
            # Python, JavaScript, C# and Rust all read the backslash and the double quote the same way
            if ($text -eq '\' -or $text -eq '"') { [void] $builder.Append('\') }
            [void] $builder.Append($text)
        }
    }
    [void] $builder.Append('"')
    return $builder.ToString()
}
