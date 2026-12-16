function Get-LambekQuantitySignature {
    param([pscustomobject] $Item)

    # What a sentence of a problem says, to see that it reads the same when said back
    $holders = @(); if ($Item.PSObject.Properties['Holders']) { $holders = @($Item.Holders | ForEach-Object { $_.Key }) }
    $one = ''; if ($Item.PSObject.Properties['Holder'] -and $Item.Holder) { $one = $Item.Holder.Key }
    $other = ''; if ($Item.PSObject.Properties['Other'] -and $Item.Other) { $other = $Item.Other.Key }
    $fewer = $Item.PSObject.Properties['Fewer'] -and $Item.Fewer
    return "$($Item.Kind)|$one|$other|$($holders -join ',')|$($Item.Number.Exact())|$($Item.NounKey)|$fewer"
}
