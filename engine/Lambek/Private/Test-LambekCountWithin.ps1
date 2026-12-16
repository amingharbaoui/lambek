function Test-LambekCountWithin {
    param([string[]] $Narrow, [string[]] $Wide, [object[]] $Known)

    # Whether every one of the narrow is one of the wide, and what it rests on: nothing when the wide is a part of the
    # narrow ("chats noirs" are "chats"); else the fewest rules told that say it (the reasoning on kinds); $null when
    # nothing told says it
    if (@($Wide | Where-Object { $_ -notin $Narrow }).Count -eq 0) { return , @() }
    if ($Known.Count -eq 0) { return $null }
    $table = @{}
    $statements = [LambekCategoryStatement[]] @($Known | ForEach-Object { ConvertTo-LambekCategoryStatement -Item $_.Item -Atoms $table })
    $index = { param($atom) if (-not $table.ContainsKey($atom)) { $table[$atom] = $table.Count + 1 }; [int] $table[$atom] }
    $opposite = [LambekCategoryStatement]::new()
    $witness = $opposite.AddWitness()
    foreach ($atom in $Narrow) { $opposite.AddToWitness($witness, [int[]] @(& $index $atom)) }
    foreach ($clause in (ConvertTo-LambekCategoryClause -Atoms $Wide -Index $index -Not)) { $opposite.AddToWitness($witness, [int[]] $clause) }
    $keys = [string[]] @($Known | ForEach-Object { Get-LambekCategorySignature -Item $_.Item })
    $found = [LambekCategories]::Shortest($statements, $opposite, $keys, [LambekCategories]::DefaultBudget)
    if (-not $found) { return $null }
    return , @($found.Indices | ForEach-Object { $Known[$_] })
}
