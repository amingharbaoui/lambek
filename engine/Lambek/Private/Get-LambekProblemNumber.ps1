function Get-LambekProblemNumber {
    param([string] $Word, [string] $Language)

    # "2", "deux", "une", "1,5": the number, exact; nothing for a word that is none
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $value = "$([LambekNumberWords]::Digitize($Word, $Language))".Trim()
    if ($value -in @($general['One'])) { $value = '1' }
    if ($value -notmatch '^\d+(?:[.,]\d+)?$') { return $null }
    if ($value -match '[.,]') {
        $parts = $value -split '[.,]'
        $whole = [System.Numerics.BigInteger]::Parse($parts[0] + $parts[1])
        return [LambekRational]::new($whole, [System.Numerics.BigInteger]::Pow(10, $parts[1].Length))
    }
    return [LambekRational]::new([System.Numerics.BigInteger]::Parse($value), 1)
}
