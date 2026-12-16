function Select-LambekBoundedType {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Type,

        [int] $MaxWidth = 3,

        [int] $MaxTypes = 2,

        # The types the word already has: they count in the bound
        [string[]] $Known = @()
    )

    # Width of a type: its number of simple types. Kept: width <= MaxWidth, not already known;
    # the narrowest first (then by text), and no more than MaxTypes - |Known| of them
    $room = $MaxTypes - @($Known).Count
    if ($room -le 0) { return @() }
    $kept = [System.Collections.Generic.List[string]]::new()
    foreach ($one in $Type) {
        $width = @(ConvertFrom-LambekType -Type $one).Count
        if ($width -gt $MaxWidth) { continue }
        if ($Known -ccontains $one -or $kept.Contains($one)) { continue }
        $kept.Add($one)
    }
    $kept.Sort([System.Comparison[string]] {
            param($a, $b)
            $widthA = @(ConvertFrom-LambekType -Type $a).Count
            $widthB = @(ConvertFrom-LambekType -Type $b).Count
            if ($widthA -ne $widthB) { return $widthA.CompareTo($widthB) }
            return [string]::CompareOrdinal($a, $b)
        })
    if ($kept.Count -gt $room) { $kept.RemoveRange($room, $kept.Count - $room) }
    return $kept.ToArray()
}
