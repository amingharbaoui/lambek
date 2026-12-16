function Complete-LambekAnswer {
    param(
        [System.Collections.Generic.List[string]] $Lines,
        [System.Collections.Generic.HashSet[int]] $Raw,
        [string] $Language,
        [string] $Register
    )

    # Every line Lambek wrote follows the rules of its language, in the user's register
    $spoken = for ($i = 0; $i -lt $Lines.Count; $i++) {
        if ($Raw.Contains($i)) { $Lines[$i]; continue }
        ConvertTo-LambekSpoken -Text $Lines[$i] -Language $Language -Register $Register
    }
    return @($spoken) -join "`n"
}
