function Measure-LambekKeyDistance {
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Source,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Target
    )

    # Typing cost: a slip to a key next door, two letters swapped, or a doubled letter costs half an edit (Native/Lambek.cs)
    return [LambekMeasure]::KeyDistance($Source, $Target, (Get-LambekKeyNeighbor))
}
