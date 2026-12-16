function ConvertTo-LambekWordPattern {
    param([string[]] $Names)

    # Longest first, each letter with or without its accents: "telechargements" also reads with its accents
    $accents = Get-LambekAccentClass
    $sorted = @($Names | Sort-Object @{ Expression = { $_.Length }; Descending = $true }, { $_ })
    $parts = foreach ($name in $sorted) {
        $builder = [System.Text.StringBuilder]::new()
        foreach ($character in $name.ToCharArray()) {
            $letter = [string] $character
            if ($letter -eq ' ') { [void] $builder.Append('\s+') }
            elseif ($accents.ContainsKey($letter)) { [void] $builder.Append($accents[$letter]) }
            else { [void] $builder.Append([regex]::Escape($letter)) }
        }
        $builder.ToString()
    }
    return ($parts -join '|')
}
