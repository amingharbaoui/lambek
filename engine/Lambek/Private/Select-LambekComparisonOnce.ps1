function Select-LambekComparisonOnce {
    param([object[]] $Items, [scriptblock] $Key)

    # Each once, in the order they came: a sentence of several said back once, a thing told listed once
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($item in $Items) { if ($seen.Add("$(& $Key $item)")) { $item } }
}
