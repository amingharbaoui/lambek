function Get-LambekRouter {
    # The router, built once from its examples (Data/acts.json): each example is a vector of how it is written and of
    # its words, nothing downloaded and no dictionary needed
    [CmdletBinding()]
    param(
        [string] $Path
    )

    if (-not $Path -and $script:Router) { return $script:Router }
    $file = $Path
    if (-not $file) { $file = Join-Path $PSScriptRoot '../Data/acts.json' }
    $data = Get-Content -LiteralPath $file -Raw -Encoding utf8 | ConvertFrom-Json
    $router = [LambekRouter]::new()
    $router.Passes = [int] $data.Router.Passes
    foreach ($weight in $data.Router.Weights.PSObject.Properties) { $router.Weights[$weight.Name] = [double] $weight.Value }
    foreach ($example in $data.Examples) {
        $router.Add($example.Act, $example.Language, $example.Text, [LambekRouter]::Surface($example.Text, (Get-LambekSmallWord -Language $example.Language)))
    }
    $built = [pscustomobject]@{
        Router     = $router
        Neighbours = [int] $data.Router.Neighbours
        Margin     = [double] $data.Router.Margin
        Similarity = [double] $data.Router.Similarity
        Acts       = @($data.Acts.PSObject.Properties.Name)
    }
    if (-not $Path) { $script:Router = $built }
    return $built
}
