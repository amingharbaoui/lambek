function Test-LambekTalkWord {
    param(
        [string] $Word,
        [string] $Expected
    )

    # Same word, or one typo in a long word: "fracais" for "francais"
    if ($Word -eq $Expected) { return $true }
    if ($Expected.Length -lt 5 -or [math]::Abs($Word.Length - $Expected.Length) -gt 1) { return $false }
    return (Measure-LambekEditDistance -Source $Word -Target $Expected).Distance -le 1
}
