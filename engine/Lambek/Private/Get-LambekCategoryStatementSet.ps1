function Get-LambekCategoryStatementSet {
    param([System.Collections.Generic.List[object]] $Premises)

    # The premises as statements for the reasoner, with the atoms they name
    $atoms = @{}
    $statements = [LambekCategoryStatement[]] @($Premises | ForEach-Object { ConvertTo-LambekCategoryStatement -Item $_.Item -Atoms $atoms })
    # (what the dictionaries said: a kind a word is, or the contrary of a word)
    $fromBook = { param($item) ($item.PSObject.Properties['Circle'] -and $item.Circle) -or ($item.PSObject.Properties['Contrary'] -and $item.Contrary) }
    # What was told comes before what the dictionary says: a kind it gives that makes the sentences told contradict each
    # other is left out of the premises ("Nemo est un dauphin", "Nemo n'est pas un poisson": a dauphin is a poisson in
    # one sense only). Not two contraries: "petit" and "grand" told of Rex cannot both be true, whatever sense each has,
    # and it is said
    while (-not [LambekCategories]::Satisfiable($statements)) {
        $book = @([LambekCategories]::Smallest($statements, $null) | Where-Object { -not $Premises[$_].Fact -and (& $fromBook $Premises[$_].Item) -and -not ($Premises[$_].Item.PSObject.Properties['Contrary'] -and $Premises[$_].Item.Contrary) } | Sort-Object -Descending)
        if ($book.Count -eq 0) { break }
        foreach ($i in $book) { $Premises.RemoveAt($i) }
        $atoms = @{}
        $statements = [LambekCategoryStatement[]] @($Premises | ForEach-Object { ConvertTo-LambekCategoryStatement -Item $_.Item -Atoms $atoms })
    }
    return [pscustomobject]@{ Atoms = $atoms; Statements = $statements }
}
