function Get-LambekQuantityType {
    # The kinds of things read that are quantities, a number with or without what it counts ("3", "3 days", "2 km"):
    # never a thing of the packs (a place, a file), so a sentence with one is told like "3 cats"
    @(Get-LambekEntityRule | Where-Object { $_.Kind -in 'number', 'unit', 'duration' } | ForEach-Object { "$($_.Name)" }) + @('number') | Select-Object -Unique
}
